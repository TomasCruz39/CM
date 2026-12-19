#!/usr/bin/env bash
# Ponto 7, parte B: débito total com vários UEs a enviar ao mesmo tempo, e quem satura.
#
#   ./scripts/ponto7_iperf.sh                 # 1, 5, 10 e 20 UEs em paralelo (~5 min)
#   ./scripts/ponto7_iperf.sh 1 5 10 20 40    # outros níveis (até 100 UEs)
#   SEGUNDOS=30 ./scripts/ponto7_iperf.sh
#
# Se o gNB e o UE das abas 1 e 2 estiverem a correr, o script pára-os. Pede a password do sudo.
#
#   1. Reinicia o SMF, a UPF e o AMF e arranca um gNB (como a parte A).
#   2. Liga tantos UEs quanto o maior nível (nr-ue -n, IMSIs 001010000000101 em diante) e espera pelas sessões.
#   3. Arranca um servidor iperf3 por UE no PC, em 10.45.0.1 (portas 5301 em diante), do outro lado da UPF.
#   4. Para cada nível K e cada sentido (uplink UE -> PC, downlink PC -> UE): K clientes iperf3 ao mesmo
#      tempo, cada um no namespace do seu UE, TCP sem limite (-b 0), SEGUNDOS segundos.
#   5. Grava a CPU e a RAM de cada processo a cada segundo durante tudo.
# Resultados em evidencias/medicoes/p07_iperf_<data>/: resumo.txt, niveis.csv (débito e janela de cada
# teste), processos.csv e o JSON de cada cliente. Gráficos: python3 scripts/p07_graficos_iperf.py <pasta>
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo --preserve-env=SEGUNDOS,PRIMEIRO,RUN "$0" "$@"

NIVEIS=("$@"); [[ ${#NIVEIS[@]} -gt 0 ]] || NIVEIS=(1 5 10 20)
SEGUNDOS=${SEGUNDOS:-20}
PRIMEIRO=${PRIMEIRO:-001010000000101}
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
RUN=${RUN:-$PROJ/evidencias/medicoes/p07_iperf_$(date +%Y%m%d_%H%M%S)}
[[ $RUN = /* ]] || RUN=$PROJ/$RUN
HZ=$(getconf CLK_TCK)
PORTA0=5301
MAX=$(printf '%s\n' "${NIVEIS[@]}" | sort -n | tail -1)

if pgrep -x nr-gnb >/dev/null || pgrep -x nr-ue >/dev/null; then
  echo "== A parar o gNB e o UE que estavam a correr (abas 1 e 2)"
  pkill -x nr-ue; pkill -x nr-gnb; sleep 2
fi
mkdir -p "$RUN/json"
PIDS=()
parar() { for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; PIDS=(); pkill -f "iperf3 -s -B 10.45.0.1 -p 5[3-4]" 2>/dev/null; pkill -x nr-ue; pkill -x nr-gnb; }
trap 'parar; chown -R "${SUDO_USER:-root}:" "$RUN" 2>/dev/null' EXIT

agora() { date +%s.%N; }
metrica() { curl -s -m2 "http://$1:9090/metrics" | awk -v m="$2" '$1 == m {print $2}'; }
amostrar_processos() { # igual à parte A: CPU (% de um core) e RAM por processo, a cada segundo
  declare -A ant
  echo "t,processo,pid,cpu_pct,rss_mb"
  while :; do
    local t; t=$(agora)
    for pid in $(pgrep -f '^/usr/bin/open5gs-|nr-gnb|nr-ue|/usr/bin/mongod|iperf3'); do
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

echo "== Reiniciar SMF, UPF e AMF"
systemctl restart open5gs-smfd open5gs-upfd && sleep 1 && systemctl restart open5gs-amfd
for _ in $(seq 60); do [[ $(metrica 127.0.0.4 pfcp_peers_active) == 1 ]] && break; sleep 1; done
[[ $(metrica 127.0.0.4 pfcp_peers_active) == 1 ]] || { echo "O SMF não se associou à UPF em 60 s"; exit 1; }

echo "== gNB"
for tentativa in 1 2 3 4 5; do
  "$UERANSIM/build/nr-gnb" -c "$CFG/cm-gnb.yaml" >"$RUN/gnb.log" 2>&1 & gnb=$!
  for _ in $(seq 25); do grep -qE "NG Setup procedure is successful|could not connect|failed" "$RUN/gnb.log" && break; sleep 0.2; done
  grep -q "NG Setup procedure is successful" "$RUN/gnb.log" && break
  kill "$gnb" 2>/dev/null; wait "$gnb" 2>/dev/null; echo "   tentativa $tentativa falhou, nova tentativa em 2 s"; sleep 2
done
grep -q "NG Setup procedure is successful" "$RUN/gnb.log" || { echo "O gNB não fez NG Setup (ver $RUN/gnb.log)"; exit 1; }
PIDS+=("$gnb")

echo "== $MAX UEs"
"$UERANSIM/build/nr-ue" -c "$CFG/cm-ue.yaml" -i "imsi-$PRIMEIRO" -n "$MAX" >"$RUN/ue.log" 2>&1 & PIDS+=($!)
for _ in $(seq 120); do
  [[ $(grep -c "is up in namespace" "$RUN/ue.log") -ge $MAX ]] && break; sleep 0.5
done
mapfile -t NS < <(grep -o "namespace\[ueransim-[0-9]*-internet-psi1\]" "$RUN/ue.log" | sed 's/namespace\[//;s/\]//' | sort -u)
echo "   ${#NS[@]}/$MAX UEs com sessão e interface"
[[ ${#NS[@]} -ge $MAX ]] || { echo "Faltam UEs (ver $RUN/ue.log)"; exit 1; }

echo "== $MAX servidores iperf3 em 10.45.0.1 (portas $PORTA0 a $((PORTA0 + MAX - 1)))"
for ((i = 0; i < MAX; i++)); do iperf3 -s -B 10.45.0.1 -p $((PORTA0 + i)) >/dev/null 2>&1 & PIDS+=($!); done
sleep 1

amostrar_processos >"$RUN/processos.csv" & PIDS+=($!)
echo "nivel,sentido,t_ini,t_fim,total_mbps,clientes_ok" >"$RUN/niveis.csv"
sleep 5   # base
for K in "${NIVEIS[@]}"; do
  for sentido in uplink downlink; do
    R=(); [[ $sentido == downlink ]] && R=(-R)
    T1=$(agora)
    for ((i = 0; i < K; i++)); do
      ip netns exec "${NS[$i]}" iperf3 -c 10.45.0.1 -p $((PORTA0 + i)) -t "$SEGUNDOS" -b 0 "${R[@]}" -J \
        >"$RUN/json/${K}_${sentido}_$i.json" 2>&1 &
    done
    wait $(jobs -p | grep -vxF -f <(printf '%s\n' "${PIDS[@]}")) 2>/dev/null
    T2=$(agora)
    read -r TOT OKC < <(python3 -I - "$RUN/json" "$K" "$sentido" <<'EOF'
import json, sys, pathlib
d, k, s = pathlib.Path(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
tot, ok = 0.0, 0
for i in range(k):
    try:
        j = json.loads((d / f"{k}_{s}_{i}.json").read_text())
        tot += j["end"]["sum_received"]["bits_per_second"]; ok += 1
    except Exception:
        pass
print(f"{tot/1e6:.1f} {ok}")
EOF
)
    echo "$K,$sentido,$T1,$T2,$TOT,$OKC" >>"$RUN/niveis.csv"
    printf "   %3d UEs %-8s %9.1f Mbit/s no total  (%d/%d clientes)\n" "$K" "$sentido" "$TOT" "$OKC" "$K"
    sleep 3
  done
done
parar; sleep 1

# CPU média de cada processo durante cada teste (iperf3 somados: cliente e servidor contam como "iperf3")
{
  echo "# Ponto 7, parte B   $(date '+%Y-%m-%d %H:%M:%S')"
  echo "# $(nproc) CPUs. $MAX UEs ligados (IMSIs $PRIMEIRO em diante); K clientes iperf3 TCP sem limite, $SEGUNDOS s, para 10.45.0.1."
  echo "# Dados: ${RUN#$PROJ/}/"
  echo
  printf "%-6s %-9s %12s   %s\n" UEs sentido "total Mbit/s" "CPU média (% de um core) dos processos mais carregados"
  tail -n +2 "$RUN/niveis.csv" | while IFS=, read -r K s a b tot ok; do
    cpu=$(awk -F, -v a="$a" -v b="$b" 'NR>1 && $1>=a+2 && $1<=b {k=$2; if (k ~ /^open5gs-/) sub(/^open5gs-/,"",k); c[k]+=$4; t[$1]=1}
      END{nt=length(t); for (k in c) printf "%s %.0f\n", k, c[k]/(nt?nt:1)}' "$RUN/processos.csv" | sort -k2 -nr | head -5 | awk '{printf "%s %s%%   ", $1, $2}')
    printf "%-6s %-9s %12.1f   %s\n" "$K" "$s" "$tot" "$cpu"
  done
} | tee "$RUN/resumo.txt"
echo
echo "Gravado em ${RUN#$PROJ/}/. Gráficos: python3 scripts/p07_graficos_iperf.py ${RUN#$PROJ/}"
echo "Volta a arrancar o gNB e o UE nas abas 1 e 2."
