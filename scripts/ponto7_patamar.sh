#!/usr/bin/env bash
# Ponto 7, parte A: lança N UEs de uma vez e mede o registo e os recursos do core e do NMS.
# Corre vários patamares seguidos com um só login.
#
#   ./scripts/ponto7_patamar.sh 10 50 100          # os três patamares (~10 min)
#   ./scripts/ponto7_patamar.sh 10                 # só um
#   LIGADOS=30 PRIMEIRO=001010000000101 ./scripts/ponto7_patamar.sh 10 50
#   REPETICOES=5 LIGADOS=20 ./scripts/ponto7_patamar.sh 10 50 100   # 5 corridas seguidas, para a estatística
#
# Se o gNB e o UE das abas 1 e 2 estiverem a correr, o script pára-os e arranca o seu próprio gNB.
# Pede a password do sudo e a do NMS (utilizador admin, ou NMS_USER=...) uma vez. A do NMS não fica em lado nenhum.
#
# Em cada patamar:
#   1. Reinicia o SMF, a UPF e o AMF (sem fantasmas do patamar anterior) e espera pela associação PFCP.
#   2. Arranca um gNB e espera pelo NG Setup.
#   3. Grava, a cada segundo, a CPU e a RAM de cada processo do Open5GS, do UERANSIM e do MongoDB,
#      a cada ~2 s o docker stats dos containers do NMS, e a cada 5 s quanto demora a API da página RAN.
#   4. 10 s de base (sem UEs), depois lança nr-ue -n N (todos ao mesmo tempo, IMSIs seguidos).
#   5. Espera que todos tenham sessão PDU (ou até 60 s + N s) e deixa-os ligados LIGADOS segundos.
#   6. Pára os UEs e o gNB e escreve o resumo.
# Resultados em evidencias/medicoes/p07_<data>/: resumo.txt, janelas.csv (início e fim de cada patamar,
# para os gráficos) e uma pasta por patamar com os dados em bruto. Gráficos: python3 scripts/p07_graficos.py <pasta>
# No fim o core fica sem UEs: voltar a arrancar o gNB e o UE nas abas 1 e 2.
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo --preserve-env=RUN,LIGADOS,PRIMEIRO,NMS_USER,NMS,REPETICOES,PRIMEIRA "$0" "$@"

[[ $# -ge 1 ]] || { echo "uso: $0 N [N ...]   ex.: $0 10 50 100"; exit 1; }
PATAMARES=("$@")
LIGADOS=${LIGADOS:-60}
PRIMEIRO=${PRIMEIRO:-001010000000101}
NMS=${NMS:-http://localhost:8888}
NMS_USER=${NMS_USER:-admin}
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
RUN=${RUN:-$PROJ/evidencias/medicoes/p07_$(date +%Y%m%d_%H%M%S)}   # RUN=<pasta existente> acrescenta patamares a um teste anterior
[[ $RUN = /* ]] || RUN=$PROJ/$RUN
REPETICOES=${REPETICOES:-1}   # >1: corridas seguidas (uma de cada vez) em $RUN/corrida_1, corrida_2, ...
PRIMEIRA=${PRIMEIRA:-1}       # número da primeira corrida: PRIMEIRA=6 RUN=<pasta> acrescenta corrida_6, corrida_7, ...
BASE=$RUN
COOKIE=$BASE/.cookie
HZ=$(getconf CLK_TCK)

if pgrep -x nr-gnb >/dev/null || pgrep -x nr-ue >/dev/null; then
  echo "== A parar o gNB e o UE que estavam a correr (abas 1 e 2)"
  pkill -x nr-ue; pkill -x nr-gnb; sleep 2
fi
MAX=$(printf '%s\n' "${PATAMARES[@]}" | sort -n | tail -1)
ULTIMO=$(printf "%015d" $((10#$PRIMEIRO + MAX - 1)))
EXISTEM=$(mongosh --quiet open5gs --eval "db.subscribers.countDocuments({imsi: {\$gte: '$PRIMEIRO', \$lte: '$ULTIMO'}})")
[[ $EXISTEM == "$MAX" ]] || { echo "Só há $EXISTEM dos $MAX subscritores $PRIMEIRO..$ULTIMO (./scripts/subscritores_massa.sh mongosh)"; exit 1; }

mkdir -p "$RUN"
PIDS=()
parar() { for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; PIDS=(); pkill -x nr-ue 2>/dev/null; pkill -x nr-gnb 2>/dev/null; }
trap 'parar; rm -f "$COOKIE"; chown -R "${SUDO_USER:-root}:" "$BASE" 2>/dev/null' EXIT

read -rsp "Password do NMS ($NMS_USER): " PASS; echo
printf '{"username":"%s","password":"%s"}' "$NMS_USER" "$PASS" |
  curl -s -c "$COOKIE" -H 'Content-Type: application/json' --data @- "$NMS/api/auth/login" | grep -q '"success":true' ||
  { echo "Login no NMS falhou"; exit 1; }
unset PASS

agora() { date +%s.%N; }
dif() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
metrica() { curl -s -m2 "http://$1:9090/metrics" | awk -v m="$2" '$1 == m {print $2}'; }

# CPU (% de um core) e RAM (MB) por processo, a cada segundo, a partir do /proc (utime+stime)
amostrar_processos() {
  declare -A ant
  echo "t,processo,pid,cpu_pct,rss_mb"
  while :; do
    local t; t=$(agora)
    for pid in $(pgrep -f '^/usr/bin/open5gs-|nr-gnb|nr-ue|/usr/bin/mongod'); do
      { read -r -a s </proc/"$pid"/stat; } 2>/dev/null || continue  # o processo pode ter acabado
      local nome=${s[1]//[()]/} ticks=$((s[13] + s[14]))
      local rss; rss=$(awk '/^VmRSS/{print $2}' /proc/"$pid"/status 2>/dev/null)
      if [[ -n ${ant[$pid]:-} ]]; then
        awk -v t="$t" -v n="$nome" -v p="$pid" -v d=$((ticks - ${ant[$pid]%:*})) -v ta="${ant[$pid]#*:}" -v hz="$HZ" -v r="${rss:-0}" \
          'BEGIN{printf "%.1f,%s,%s,%.1f,%.1f\n", t, n, p, d/hz/(t-ta)*100, r/1024}'
      fi
      ant[$pid]=$ticks:$t
    done
    sleep 1
  done
}
amostrar_docker() {
  echo "t,container,cpu_pct,mem"
  while :; do
    local t; t=$(agora)
    docker stats --no-stream --format '{{.Name}},{{.CPUPerc}},{{.MemUsage}}' |
      awk -F, -v t="$t" '{sub(/%/,"",$2); split($3,m," / "); printf "%.1f,%s,%s,%s\n", t, $1, $2, m[1]}'
  done
}
amostrar_api() {
  echo "t,segundos,ues_na_resposta"
  while :; do
    local t; t=$(agora)
    local r; r=$(curl -s -m20 -b "$COOKIE" -w '\n%{time_total}' "$NMS/api/interface-status")
    local s; s=$(tail -n1 <<<"$r")
    local u; u=$(head -n -1 <<<"$r" | grep -o '"imsi":"[0-9]*"' | sort -u | wc -l)
    awk -v t="$t" -v s="$s" -v u="$u" 'BEGIN{printf "%.1f,%s,%s\n", t, s, u}'
    sleep 5
  done
}

# Tempo de cada UE desde o arranque do nr-ue (o log tem o IMSI em cada linha: [hora] [IMSI|nas] ...)
tempos() {
  grep "$1" "$2" | sed -E 's/^\[([^]]+)\] \[(imsi-)?([0-9]+)\|.*/\1 \3/' |
    while read -r d h imsi; do echo "$imsi $(date -d "$d $h" +%s.%N)"; done |
    awk -v t0="$3" '!v[$1]++ {printf "%.3f\n", $2-t0}' | sort -g
}
estat() { awk '{v[++n]=$1; s+=$1} END{if(!n){print "-"; exit} m=(n%2)?v[(n+1)/2]:(v[n/2]+v[n/2+1])/2; p=v[int(n*0.9+0.999)];
  printf "n=%d  média %.2f  mediana %.2f  p90 %.2f  mín %.2f  máx %.2f\n", n, s/n, m, p, v[1], v[n]}'; }
recursos() { # por nome: CPU média e máxima na carga, RAM na base e máxima
  awk -F, -v b="$1" -v f="$2" 'NR>1 {
      k=$2; if ($1 < b) {rb[k]=$5} else if ($1 <= f) {n[k]++; c[k]+=$4; if ($4>cm[k]) cm[k]=$4; if ($5>rm[k]) rm[k]=$5}
    } END { for (k in n) printf "%-16s %8.1f %8.1f %10.1f %10.1f\n", k, c[k]/n[k], cm[k], rb[k], rm[k] }' "$3" | sort
}
docker_res() {
  awk -F, -v b="$1" -v f="$2" 'function mb(x){ if (x~/GiB/) return x*1024; if (x~/KiB/) return x/1024; return x+0 }
    NR>1 { k=$2; if ($1 < b) {rb[k]=mb($4)} else if ($1 <= f) {n[k]++; c[k]+=$3; if ($3>cm[k]) cm[k]=$3; if (mb($4)>rm[k]) rm[k]=mb($4)} }
    END { for (k in n) printf "%-22s %8.1f %8.1f %10.1f %10.1f\n", k, c[k]/n[k], cm[k], rb[k], rm[k] }' "$3" | sort
}

patamar() {
  local N=$1 D=$RUN/patamar_$1
  local ULT; ULT=$(printf "%015d" $((10#$PRIMEIRO + N - 1)))
  mkdir -p "$D"
  echo
  echo "################ Patamar de $N UEs ################"
  echo "== Reiniciar SMF, UPF e AMF"
  systemctl restart open5gs-smfd open5gs-upfd && sleep 1 && systemctl restart open5gs-amfd
  for _ in $(seq 60); do [[ $(metrica 127.0.0.4 pfcp_peers_active) == 1 ]] && break; sleep 1; done
  [[ $(metrica 127.0.0.4 pfcp_peers_active) == 1 ]] || { echo "O SMF não se associou à UPF em 60 s"; return 1; }
  echo "   SMF e UPF associados"

  echo "== gNB"
  # O AMF acabou de reiniciar e pode ainda não aceitar ligações SCTP; o gNB do UERANSIM não volta a tentar sozinho
  local tentativa gnb
  for tentativa in 1 2 3 4 5; do
    "$UERANSIM/build/nr-gnb" -c "$CFG/cm-gnb.yaml" >"$D/gnb.log" 2>&1 & gnb=$!
    for _ in $(seq 25); do grep -qE "NG Setup procedure is successful|could not connect|failed" "$D/gnb.log" && break; sleep 0.2; done
    grep -q "NG Setup procedure is successful" "$D/gnb.log" && break
    kill "$gnb" 2>/dev/null; wait "$gnb" 2>/dev/null
    echo "   tentativa $tentativa falhou ($(grep -m1 -oE 'could not connect: [A-Za-z ]+|failed.*' "$D/gnb.log")), nova tentativa em 2 s"
    sleep 2
  done
  grep -q "NG Setup procedure is successful" "$D/gnb.log" || { echo "O gNB não fez NG Setup (ver $D/gnb.log)"; return 1; }
  PIDS+=("$gnb")
  echo "   NG Setup feito (tentativa $tentativa)"

  local T_INICIO; T_INICIO=$(agora)
  amostrar_processos >"$D/processos.csv" & PIDS+=($!)
  amostrar_docker >"$D/docker.csv" & PIDS+=($!)
  amostrar_api >"$D/api_nms.csv" & PIDS+=($!)
  echo "== 10 s de base, sem UEs"
  sleep 10

  echo "== $N UEs de uma vez ($PRIMEIRO a $ULT)"
  local T0; T0=$(agora)
  "$UERANSIM/build/nr-ue" -c "$CFG/cm-ue.yaml" -i "imsi-$PRIMEIRO" -n "$N" >"$D/ue.log" 2>&1 & PIDS+=($!)
  local OK LIMITE=$((60 + N))
  while :; do
    OK=$(grep -c "PDU Session establishment is successful" "$D/ue.log")
    [[ $OK -ge $N ]] && break
    awk -v a="$T0" -v b="$(agora)" -v l=$LIMITE 'BEGIN{exit !(b-a>l)}' && break
    sleep 0.5
  done
  local T_TODOS; T_TODOS=$(agora)
  echo "   $OK/$N com sessão PDU ao fim de $(dif "$T0" "$T_TODOS") s; ficam ligados $LIGADOS s"
  sleep "$LIGADOS"
  local T_FIM; T_FIM=$(agora)
  local UES_AMF SESS_SMF SESS_UPF
  UES_AMF=$(metrica 127.0.0.5 ran_ue); SESS_SMF=$(metrica 127.0.0.4 ues_active); SESS_UPF=$(metrica 127.0.0.7 fivegs_upffunction_upf_sessionnbr)
  parar; sleep 2
  echo "$N,$T_INICIO,$T0,$T_TODOS,$T_FIM" >>"$RUN/janelas.csv"

  tempos "Initial Registration is successful" "$D/ue.log" "$T0" >"$D/t_registo.txt"
  tempos "PDU Session establishment is successful" "$D/ue.log" "$T0" >"$D/t_pdu.txt"
  {
    echo "################ Patamar de $N UEs   $(date -d @"${T0%.*}" '+%Y-%m-%d %H:%M:%S')"
    echo "# nr-ue -n $N (todos ao mesmo tempo), IMSIs $PRIMEIRO a $ULT, $LIGADOS s ligados. Dados: ${D#$PROJ/}/"
    echo
    echo "== Registo (segundos desde o arranque do nr-ue)"
    echo "registo concluído:     $(estat <"$D/t_registo.txt")"
    echo "sessão PDU:            $(estat <"$D/t_pdu.txt")"
    echo "com sessão PDU:        $OK/$N   (todos ao fim de $(dif "$T0" "$T_TODOS") s)"
    echo "reject/failure no log: $(grep -ciE 'reject|failure' "$D/ue.log")"
    echo "no fim: AMF ran_ue=$UES_AMF  SMF ues_active=$SESS_SMF  UPF sessões=$SESS_UPF"
    echo
    echo "== CPU (% de um core) e RAM (MB) por processo: média e máximo durante a carga, RAM na base e máxima"
    printf "%-16s %8s %8s %10s %10s\n" processo cpu_med cpu_max ram_base ram_max
    recursos "$T0" "$T_FIM" "$D/processos.csv"
    echo
    echo "== Containers do NMS (docker stats)"
    printf "%-22s %8s %8s %10s %10s\n" container cpu_med cpu_max ram_base ram_max
    docker_res "$T0" "$T_FIM" "$D/docker.csv"
    echo
    echo "== API da página RAN (/api/interface-status), de 5 em 5 s, durante a carga"
    awk -F, -v b="$T0" -v f="$T_FIM" 'NR>1 && $1>=b && $1<=f {n++; s+=$2; if ($2>m) m=$2; u=$3}
      END{if(n) printf "pedidos %d  média %.3f s  máx %.3f s  UEs na última resposta %d\n", n, s/n, m, u}' "$D/api_nms.csv"
    echo
  } | tee -a "$RUN/resumo.txt"
}

for ((corrida = PRIMEIRA; corrida < PRIMEIRA + REPETICOES; corrida++)); do
  if [[ $REPETICOES -gt 1 || $PRIMEIRA -gt 1 ]]; then
    RUN=$BASE/corrida_$corrida; mkdir -p "$RUN"
    echo; echo "======================== Corrida $corrida (até $((PRIMEIRA + REPETICOES - 1))) ========================"
  fi
  [[ -s $RUN/resumo.txt ]] || {
    echo "# Ponto 7, parte A   $(date '+%Y-%m-%d %H:%M:%S')   corrida $corrida"
    echo "# $(nproc) CPUs, $(free -g | awk '/^Mem/{print $2}') GB de RAM. UERANSIM $(git -C "$UERANSIM" describe --tags --always 2>/dev/null). Patamares: ${PATAMARES[*]}, $LIGADOS s ligados"
    echo
  } >"$RUN/resumo.txt"
  [[ -s $RUN/janelas.csv ]] || echo "N,t_inicio,t_ues,t_todos,t_fim" >"$RUN/janelas.csv"

  for N in "${PATAMARES[@]}"; do
    patamar "$N" || { echo "Patamar de $N falhou: os seguintes não correm"; break 2; }
  done
  parar
done
echo "Gravado em ${BASE#$PROJ/}/. Gráficos: python3 scripts/p07_graficos.py <pasta da corrida>; estatística: python3 scripts/p07_estatistica.py ${BASE#$PROJ/}"
echo "Volta a arrancar o gNB e o UE nas abas 1 e 2."
