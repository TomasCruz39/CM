#!/usr/bin/env bash
# Ponto 10: tempos de registo no Free5GC com 10, 50 e 100 UEs, pelo mesmo método do ponto 7 (nr-ue -n N, todos ao mesmo tempo),
# para comparar com o Open5GS na mesma máquina.
#
#   ./scripts/p10_free5gc_registo.sh            # 10, 50 e 100 UEs (~5 min)
#   ./scripts/p10_free5gc_registo.sh 10 50
#   REPETICOES=10 ./scripts/p10_free5gc_registo.sh   # 10 corridas seguidas, para a estatística
#
# Sem UPF e sem o módulo gtp5g: só se mede o registo (Registration Request -> Registration Accept/Complete).
# As sessões PDU falham por não haver UPF; isso não entra na medição.
# Pede a password do sudo e, já com o Free5GC ligado, a da WebConsole (utilizador admin; até 3 tentativas)
# para criar os subscritores na base do Free5GC.
#
#   1. Pára o Open5GS (usa os mesmos IPs que o Free5GC) e arranca as funções do Free5GC (configs/free5gc/), menos a UPF.
#   2. Cria os subscritores 001010000000101.. na base free5gc pela API da WebConsole (mesma K/OPc e slice 1/010203).
#   3. Em cada patamar: reinicia o AMF do Free5GC (sem UEs fantasma), arranca o gNB (f5gc-gnb1.yaml), lança os N UEs,
#      espera pelo registo de todos e grava a CPU e a RAM de cada função a cada segundo.
#   4. Pára o Free5GC e volta a arrancar o Open5GS.
# Resultados em evidencias/medicoes/p10_free5gc_<data>/.
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo --preserve-env=REPETICOES,PRIMEIRO "$0" "$@"

PATAMARES=("$@"); [[ ${#PATAMARES[@]} -gt 0 ]] || PATAMARES=(10 50 100)
PRIMEIRO=${PRIMEIRO:-001010000000101}
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
F5=${F5:-$USER_HOME/dl/free5gc}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/free5gc
UECFG=$PROJ/configs/ueransim
RUN=$PROJ/evidencias/medicoes/p10_free5gc_$(date +%Y%m%d_%H%M%S)
LOG=$RUN/logs_free5gc
HZ=$(getconf CLK_TCK)
NFS=(nrf amf smf udr pcf udm nssf ausf)   # ordem do run.sh do Free5GC, sem a UPF
MAX=$(printf '%s\n' "${PATAMARES[@]}" | sort -n | tail -1)

[[ -x $F5/bin/amf && -x $F5/webconsole/bin/webconsole ]] || { echo "Falta compilar o Free5GC ou a WebConsole em $F5"; exit 1; }
mkdir -p "$RUN" "$LOG"
pkill -x nr-ue; pkill -x nr-gnb
LIGADOS=$(systemctl list-units 'open5gs-*' --state=active --no-legend --plain | awk '{print $1}')
# Se uma corrida anterior foi interrompida e deixou o Open5GS parado, no fim arrancam os serviços ativados no boot
[[ -n $LIGADOS ]] || LIGADOS=$(systemctl list-unit-files 'open5gs-*' --state=enabled --no-legend --plain | awk '{print $1}')
PIDS=()
parar_f5() { pkill -f "^bin/[a-z]+ -c $CFG/" 2>/dev/null; sleep 1; pkill -9 -f "^bin/[a-z]+ -c $CFG/" 2>/dev/null; }
fim() {
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done
  pkill -x nr-ue; pkill -x nr-gnb; parar_f5
  echo "== Voltar a arrancar o Open5GS"
  [[ -n $LIGADOS ]] && systemctl start $LIGADOS
  chown -R "${SUDO_USER:-root}:" "$RUN" 2>/dev/null
}
trap fim EXIT


echo "== Parar o Open5GS ($(wc -w <<<"$LIGADOS") serviços; voltam a arrancar no fim)"
systemctl stop $LIGADOS
arranca_nf() { (cd "$F5" && exec "bin/$1" -c "$CFG/${1}cfg.yaml" >>"$LOG/$1.log" 2>&1) & }
echo "== Free5GC sem UPF: ${NFS[*]}"
for nf in "${NFS[@]}"; do arranca_nf "$nf"; sleep 1; done
for _ in $(seq 30); do ss -lnS | grep -q '127.0.0.18:38412' && break; sleep 0.5; done
ss -lnS | grep -q '127.0.0.18:38412' || { echo "O AMF do Free5GC não está à escuta (ver $LOG/amf.log)"; exit 1; }

echo "== Subscritores na base free5gc ($PRIMEIRO, $MAX)"
(cd "$F5/webconsole" && exec bin/webconsole -c "$CFG/webuicfg.yaml" >"$LOG/webconsole.log" 2>&1) & WEB=$!
cat >"$RUN/.cria.py" <<'EOF'
import getpass, json, sys, time, urllib.request
primeiro, n = int(sys.argv[1]), int(sys.argv[2])
API = "http://127.0.0.1:5000/api"
def pede(metodo, caminho, corpo=None, token=None):
    r = urllib.request.Request(API + caminho, method=metodo, data=json.dumps(corpo).encode() if corpo is not None else None,
                               headers={"Content-Type": "application/json", **({"Token": token} if token else {})})
    with urllib.request.urlopen(r, timeout=10) as resp:
        t = resp.read()
        return json.loads(t) if t else None
for _ in range(30):   # esperar que a WebConsole responda
    try:
        urllib.request.urlopen("http://127.0.0.1:5000/", timeout=2); break
    except Exception:
        time.sleep(1)
token = None
for tentativa in range(3):   # o getpass pede a password no terminal; não passa por argumentos nem ficheiros
    senha = getpass.getpass("Password da WebConsole do Free5GC (admin): ")
    try:
        token = pede("POST", "/login", {"username": "admin", "password": senha})["access_token"]; break
    except Exception:
        print(f"   Password errada ({len(senha)} caracteres recebidos). Tenta outra vez.", file=sys.stderr)
if not token:
    sys.exit("Login na WebConsole falhou 3 vezes")
K, OPC = "465B5CE8B199B49FAA5F0A2EE238A6BC", "E8ED289DEBA952E4283B54E88E6183CA"
ambr = {"uplink": "1 Gbps", "downlink": "1 Gbps"}
dnn = {"internet": {"sscModes": {"defaultSscMode": "SSC_MODE_1", "allowedSscModes": ["SSC_MODE_2", "SSC_MODE_3"]},
                    "pduSessionTypes": {"defaultSessionType": "IPV4", "allowedSessionTypes": ["IPV4"]},
                    "sessionAmbr": ambr, "5gQosProfile": {"5qi": 9, "arp": {"priorityLevel": 8}, "priorityLevel": 8}}}
t0 = time.time()
for i in range(n):
    imsi = f"{primeiro + i:015d}"
    sub = {"plmnID": "00101", "ueId": f"imsi-{imsi}",
           "AuthenticationSubscription": {"authenticationManagementField": "8000", "authenticationMethod": "5G_AKA",
               "sequenceNumber": "000000000001", "milenage": {"op": {"encryptionAlgorithm": 0, "encryptionKey": 0, "opValue": ""}},
               "opc": {"encryptionAlgorithm": 0, "encryptionKey": 0, "opcValue": OPC},
               "permanentKey": {"encryptionAlgorithm": 0, "encryptionKey": 0, "permanentKeyValue": K}},
           "AccessAndMobilitySubscriptionData": {"gpsis": [f"msisdn-09{imsi[-9:]}"], "subscribedUeAmbr": ambr,
               "nssai": {"defaultSingleNssais": [{"sst": 1, "sd": "010203", "isDefault": True}], "singleNssais": []}},
           "SessionManagementSubscriptionData": [{"singleNssai": {"sst": 1, "sd": "010203"}, "dnnConfigurations": dnn}],
           "SmfSelectionSubscriptionData": {"subscribedSnssaiInfos": {"01010203": {"dnnInfos": [{"dnn": "internet"}]}}},
           "AmPolicyData": {"subscCats": ["free5gc"]},
           "SmPolicyData": {"smPolicySnssaiData": {"01010203": {"snssai": {"sst": 1, "sd": "010203"},
                                                               "smPolicyDnnData": {"internet": {"dnn": "internet"}}}}},
           "FlowRules": [], "QosFlows": [], "ChargingDatas": []}
    try: pede("DELETE", f"/subscriber/imsi-{imsi}/00101", token=token)
    except Exception: pass
    pede("POST", f"/subscriber/imsi-{imsi}/00101", sub, token)
print(f"   {n} subscritores em {time.time() - t0:.1f} s (pela API da WebConsole, um pedido por subscritor)")
EOF
python3 -I "$RUN/.cria.py" "$PRIMEIRO" "$MAX" || { rm -f "$RUN/.cria.py"; exit 1; }
rm -f "$RUN/.cria.py"
kill -9 $WEB 2>/dev/null

agora() { date +%s.%N; }
amostrar() {
  declare -A ant
  echo "t,processo,pid,cpu_pct,rss_mb"
  while :; do
    local t; t=$(agora)
    for pid in $(pgrep -f "^bin/[a-z]+ -c $CFG/|nr-gnb|nr-ue|/usr/bin/mongod"); do
      { read -r -a s </proc/"$pid"/stat; } 2>/dev/null || continue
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
tempos() {
  grep "$1" "$2" | sed -E 's/^\[([^]]+)\] \[(imsi-)?([0-9]+)\|.*/\1 \3/' |
    while read -r d h imsi; do echo "$imsi $(date -d "$d $h" +%s.%N)"; done |
    awk -v t0="$3" '!v[$1]++ {printf "%.3f\n", $2-t0}' | sort -g
}
estat() { awk '{v[++n]=$1; s+=$1} END{if(!n){print "-"; exit} m=(n%2)?v[(n+1)/2]:(v[n/2]+v[n/2+1])/2; p=v[int(n*0.9+0.999)];
  printf "n=%d  média %.2f  mediana %.2f  p90 %.2f  mín %.2f  máx %.2f\n", n, s/n, m, p, v[1], v[n]}'; }

REPETICOES=${REPETICOES:-1}   # >1: corridas seguidas (uma de cada vez) em corrida_1, corrida_2, ... (mesmo formato do ponto 7)
{ echo "# Ponto 10: registo no Free5GC (sem UPF)   $(date '+%Y-%m-%d %H:%M:%S')   $REPETICOES corrida(s)"
  echo "# Free5GC $(git -C "$F5" describe --tags --always 2>/dev/null), UERANSIM $(git -C "$UERANSIM" describe --tags --always 2>/dev/null), $(nproc) CPUs"
  echo; } >"$RUN/resumo.txt"

for ((corrida = 1; corrida <= REPETICOES; corrida++)); do
  C=$RUN/corrida_$corrida; mkdir -p "$C"
  echo "N,t_inicio,t_ues,t_todos,t_fim" >"$C/janelas.csv"
  echo; echo "======================== Free5GC, corrida $corrida de $REPETICOES ========================"
  for N in "${PATAMARES[@]}"; do
    D=$C/patamar_$N; mkdir -p "$D"
    echo "################ Free5GC, $N UEs ################"
    pkill -x nr-ue; pkill -x nr-gnb
    pkill -f "^bin/amf -c $CFG/"; sleep 1; arranca_nf amf     # AMF novo: sem registos do patamar anterior
    for _ in $(seq 30); do ss -lnS | grep -q '127.0.0.18:38412' && break; sleep 0.5; done
    for tentativa in 1 2 3 4 5; do
      "$UERANSIM/build/nr-gnb" -c "$UECFG/f5gc-gnb1.yaml" >"$D/gnb.log" 2>&1 & gnb=$!
      for _ in $(seq 25); do grep -qE "NG Setup procedure is successful|could not connect|failed" "$D/gnb.log" && break; sleep 0.2; done
      grep -q "NG Setup procedure is successful" "$D/gnb.log" && break
      kill "$gnb" 2>/dev/null; wait "$gnb" 2>/dev/null; sleep 2
    done
    grep -q "NG Setup procedure is successful" "$D/gnb.log" || { echo "O gNB não fez NG Setup (ver $D/gnb.log)"; exit 1; }
    TI=$(agora)
    amostrar >"$D/processos.csv" & AMOSTRA=$!; PIDS+=("$AMOSTRA")
    sleep 3
    T0=$(agora)
    "$UERANSIM/build/nr-ue" -c "$UECFG/cm-ue.yaml" -i "imsi-$PRIMEIRO" -n "$N" >"$D/ue.log" 2>&1 &
    for _ in $(seq $((2 * (60 + N)))); do
      [[ $(grep -c "Initial Registration is successful" "$D/ue.log") -ge $N ]] && break; sleep 0.5
    done
    TT=$(agora)
    sleep 10
    T1=$(agora)
    kill $AMOSTRA 2>/dev/null
    echo "$N,$TI,$T0,$TT,$T1" >>"$C/janelas.csv"
    pkill -x nr-ue; pkill -x nr-gnb; sleep 1
    tempos "Initial Registration is successful" "$D/ue.log" "$T0" >"$D/t_registo.txt"
    OK=$(wc -l <"$D/t_registo.txt")
    { echo "################ Free5GC, $N UEs, corrida $corrida"
      echo "registo concluído:     $(estat <"$D/t_registo.txt")"
      echo "registados:            $OK/$N"
      echo "SQN resync:            $(grep -c 'SQN out of range' "$D/ue.log")   cell selection failure: $(grep -c 'Cell selection failure' "$D/ue.log")"
      echo "CPU máxima (% de um core) e RAM máxima (MB) durante o patamar:"
      awk -F, -v a="$T0" -v b="$T1" 'NR>1 && $1>=a && $1<=b {k=$2; if ($4>c[k]) c[k]=$4; if ($5>r[k]) r[k]=$5}
        END{for (k in c) printf "   %-10s %6.1f %8.1f\n", k, c[k], r[k]}' "$D/processos.csv" | sort
      echo; } | tee -a "$RUN/resumo.txt"
  done
done
echo "Gravado em ${RUN#$PROJ/}/. Estatística: python3 scripts/p07_estatistica.py ${RUN#$PROJ/}"
