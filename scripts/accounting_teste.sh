#!/usr/bin/env bash
# Ponto 11 (Accounting): o NMS conta o tráfego de cada subscritor?
# O Traffic History do NMS põe um par de regras nftables (tabela inet open5gs_nms_acct, hook forward) por IP de UE,
# mas só para IPs fixos na ficha (session.ue.ipv4). Aqui mede-se com tráfego conhecido:
#   A) UE11 com IP da pool (como no guião)        -> espera-se nenhum contador
#   B) UE11 com IP fixo 10.45.0.200 (por mongosh)  -> contadores comparados com o tráfego gerado
# Tráfego: UE11 <-> UE12 (iperf3 -n) e pings para a internet (8.8.8.8), com bytes IP exatos: NP x (S + 28).
#   sudo ./scripts/accounting_teste.sh
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
USER_NAME=${SUDO_USER:-$USER}
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
B=${UERANSIM:-$USER_HOME/UERANSIM}/build
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
OUT=$PROJ/evidencias/medicoes/p11_accounting_$(date +%Y%m%d_%H%M%S).txt
LOGS=$(mktemp -d /tmp/acct.XXXXXX)
IP_FIXO=10.45.0.200 N=${N:-20M} NP=${NP:-1000} S=${S:-1000}
pgrep -x 'nr-gnb|nr-ue' >/dev/null && { echo "Já há um nr-gnb ou nr-ue a correr: pára-os primeiro"; exit 1; }

declare -A PID
espera() { local s=$1; shift; for ((i = 0; i < s * 5; i++)); do "$@" && return 0; sleep 0.2; done; return 1; }
ns() { ls /run/netns 2>/dev/null | grep -m1 "00101000000001$1-"; }
ip_ue() { ip netns exec "$(ns "$1")" ip -4 -o addr show uesimtun0 2>/dev/null | awk '{print $4}' | cut -d/ -f1; }
tem_ip() { [[ -n $(ip_ue "$1") ]]; }
liga_ue() { "$B/nr-ue" -c "$CFG/p04-$2.yaml" >"$LOGS/$1.log" 2>&1 & PID[$1]=$!; espera 40 tem_ip "$1"; }
desliga_ue() { local n; n=$(ns "$1"); kill -INT "${PID[$1]}"; wait "${PID[$1]}" 2>/dev/null; espera 10 bash -c "! ls /run/netns | grep -qx '$n'"; }
regras() { nft list table inet open5gs_nms_acct 2>/dev/null | grep -E 'comment' | sed 's/^\s*/   /'; }
bytes_nft() { nft -j list table inet open5gs_nms_acct 2>/dev/null | python3 -c "
import json,sys
for e in json.load(sys.stdin)['nftables']:
    r=e.get('rule')
    if r and r.get('comment')=='$1': print(next(x['counter']['bytes'] for x in r['expr'] if 'counter' in x)); break
else: print(0)"; }
metricas() { curl -s http://127.0.0.1:3001/metrics | grep -E '^open5gs_subscriber_(up|down)_bytes_total' | grep 0000000011 | sed 's/^/   /'; }
iperf_bytes() { # sentido up|down visto do UE11: bytes que o iperf3 diz ter enviado
  local a=(-c "$(ip_ue 2)" -B "$(ip_ue 1)" -n "$N" -J); [[ $1 == down ]] && a+=(-R)
  ip netns exec "$(ns 1)" iperf3 "${a[@]}" | python3 -c "import json,sys; print(json.load(sys.stdin)['end']['sum_sent']['bytes'])"; }

limpa() {
  for u in "${!PID[@]}"; do kill -INT "${PID[$u]}" 2>/dev/null; done
  kill ${GNB:-} ${SRV:-} 2>/dev/null; wait "${PID[@]}" ${GNB:-} ${SRV:-} 2>/dev/null   # não "wait" sozinho: esperava pelo tee
  sudo -u "$USER_NAME" "$PROJ/scripts/subscritores_guiao.sh" >/dev/null && echo "UE11 reposto (IP da pool)"
  chown "$USER_NAME": "$OUT" 2>/dev/null
}
trap limpa EXIT
exec > >(tee "$OUT") 2>&1
echo "Accounting do NMS: $(date '+%Y-%m-%d %H:%M:%S'), iperf3 -n $N por sentido entre UEs, $NP pings de $S bytes para 8.8.8.8"

"$B/nr-gnb" -c "$CFG/p04-gnb1.yaml" >"$LOGS/gnb1.log" 2>&1 & GNB=$!
espera 15 grep -q "NG Setup procedure is successful" "$LOGS/gnb1.log" || { echo "NG Setup falhou"; exit 1; }
liga_ue 2 ue12-sl1 || { echo "UE12 sem IP"; exit 1; }
ip netns exec "$(ns 2)" iperf3 -s -B "$(ip_ue 2)" >"$LOGS/iperf3.log" 2>&1 & SRV=$!

for fase in A B; do
  if [[ $fase == B ]]; then
    desliga_ue 1
    mongosh --quiet open5gs --eval "db.subscribers.updateOne({imsi: '001010000000011'}, {\$set: {'slice.0.session.0.ue': {ipv4: '$IP_FIXO'}}})" >/dev/null
  fi
  liga_ue 1 ue11 || { echo "UE11 sem IP"; exit 1; }
  echo; echo "== Fase $fase: UE11 com IP $(ip_ue 1) ($([[ $fase == A ]] && echo 'da pool, como no guião' || echo 'fixo na ficha'))"
  echo "   à espera que o NMS reconcilie as regras (corre de 60 em 60 s)..."
  [[ $fase == B ]] && espera 75 bash -c "nft list table inet open5gs_nms_acct 2>/dev/null | grep -q $IP_FIXO" || sleep 65
  echo "-- Regras nftables do NMS:"; regras || true
  t0=$(cat /sys/class/net/ogstun/statistics/rx_bytes)
  u0=$(bytes_nft up_001010000000011) d0=$(bytes_nft down_001010000000011)
  up=$(iperf_bytes up) dn=$(iperf_bytes down)
  u1=$(bytes_nft up_001010000000011) d1=$(bytes_nft down_001010000000011)
  t1=$(cat /sys/class/net/ogstun/statistics/rx_bytes)
  echo "-- Entre UEs (iperf3): enviados up $up, down $dn bytes de dados"
  echo "   contado pelo NMS: up $((u1 - u0)), down $((d1 - d0)) bytes IP; a ogstun recebeu $((t1 - t0)) bytes"
  ok=$(ip netns exec "$(ns 1)" ping -q -c "$NP" -i 0.01 -s "$S" -W 2 8.8.8.8 | grep -oP '\d+(?= received)')
  u2=$(bytes_nft up_001010000000011) d2=$(bytes_nft down_001010000000011)
  echo "-- Para a internet (ping): $NP pedidos e $ok respostas = $((NP * (S + 28))) bytes IP up, $((ok * (S + 28))) down"
  echo "   contado pelo NMS: up $((u2 - u1)), down $((d2 - d1)) bytes IP"
  echo "-- Métricas do NMS para o Prometheus (o Traffic History lê-as daqui):"; metricas || echo "   (nenhuma para o UE11)"
done
