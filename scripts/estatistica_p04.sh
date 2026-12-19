#!/usr/bin/env bash
# Medições repetidas do ponto 4, para o tratamento estatístico (médias, desvios, intervalos de confiança).
# Arranca os 2 gNBs e os 3 UEs uma vez e repete N vezes os testes de débito; mede a latência com 100 pings por caminho;
# com "varrimento" (só Open5GS) muda o AMBR do UE11 e mede o que a UPF deixa passar para cada valor.
# Tudo fica em CSV, com a hora de cada medição, e o PFCP numa captura (para confirmar o QER de cada valor do varrimento).
#   sudo CORE=open5gs N=10 ./scripts/estatistica_p04.sh varrimento
#   sudo CORE=free5gc N=10 ./scripts/estatistica_p04.sh          # com o Free5GC ligado (scripts/free5gc.sh ligar)
# Análise: python3 scripts/estatistica.py (no PC, depois de copiar as evidências)
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

USER_NAME=${SUDO_USER:-$USER}
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
CORE=${CORE:-open5gs} N=${N:-10} T=${T:-10} NV=${NV:-5} NPING=${NPING:-100}
VARR=(1 5 10 20 50 100 200)   # AMBR do UE11 no varrimento (UL = DL, Mbps)
if [[ $CORE == free5gc ]]; then
  GNB=f5gc UPF=127.0.0.8 SRV_IP=$(ip -4 -o route get 8.8.8.8 | grep -oP 'src \K\S+')
else
  GNB=p04 UPF=127.0.0.7 SRV_IP=10.45.0.1
fi
DATA=$(date +%Y%m%d_%H%M%S)
CSV=$PROJ/evidencias/medicoes/p04_estatistica_${CORE}_$DATA.csv
OUT=${CSV%.csv}.txt
PCAP=$PROJ/evidencias/capturas/p04_estatistica_${CORE}_pfcp_$DATA.pcap
LOGS=$(mktemp -d /tmp/p04e.XXXXXX)
pgrep -x 'nr-gnb|nr-ue' >/dev/null && { echo "Já há um nr-gnb ou nr-ue a correr: pára-os primeiro"; exit 1; }

# shortcut: estas funções são cópias das do ponto4_testes.sh; juntar numa biblioteca se um terceiro script precisar delas
declare -A FICH=([ue11]=p04-ue11.yaml [ue12]=p04-ue12-sl1.yaml [ue21]=p04-ue21.yaml)
declare -A IMSI=([ue11]=001010000000011 [ue12]=001010000000012 [ue21]=001010000000021)
declare -A UL=([ue11]=10 [ue12]=100 [ue21]=1) DL=([ue11]=20 [ue12]=200 [ue21]=2)
declare -A PID NS IP
GNBS=()
espera() { local s=$1; shift; for ((i = 0; i < s * 5; i++)); do "$@" && return 0; sleep 0.2; done; return 1; }
ns_de() { ls /run/netns 2>/dev/null | grep -m1 "${IMSI[$1]}"; }
tem_ip() { NS[$1]=$(ns_de "$1"); [[ -n ${NS[$1]} ]] && IP[$1]=$(ip netns exec "${NS[$1]}" ip -4 -o addr show uesimtun0 2>/dev/null | awk '{print $4}' | cut -d/ -f1) && [[ -n ${IP[$1]} ]]; }
no_ue() { local u=$1; shift; ip netns exec "${NS[$u]}" "$@"; }
liga_gnb() {
  "$UERANSIM/build/nr-gnb" -c "$CFG/$2" >"$LOGS/$1.log" 2>&1 &
  GNBS+=($!)
  espera 15 grep -q "NG Setup procedure is successful" "$LOGS/$1.log" || { echo "$1: NG Setup falhou"; return 1; }
}
liga_ue() {
  "$UERANSIM/build/nr-ue" -c "$CFG/${FICH[$1]}" >"$LOGS/$1.log" 2>&1 &
  PID[$1]=$!
  espera 30 tem_ip "$1" && echo "$1: IP ${IP[$1]}" || { echo "$1: sem IP"; tail -5 "$LOGS/$1.log"; return 1; }
}
desliga_ue() {
  local ns=${NS[$1]}
  kill -INT "${PID[$1]}" 2>/dev/null; wait "${PID[$1]}" 2>/dev/null
  espera 10 bash -c "! ls /run/netns 2>/dev/null | grep -qx '$ns'" || ip netns delete "$ns" 2>/dev/null
}
debito() { # ue UL|DL tcp|udp [Mbps]: Mbps no recetor
  local a=(-c "$SRV_IP" -B "${IP[$1]}" -t "$T" -f m)
  [[ $2 == DL ]] && a+=(-R)
  [[ $3 == udp ]] && a+=(-u -b "${4}M")
  no_ue "$1" timeout $((T + 15)) iperf3 "${a[@]}" 2>&1 | grep receiver | tail -1 | grep -oE '[0-9.]+ Mbits/sec' | cut -d' ' -f1
}
# Contadores do kernel por troço em lo (iguais aos do teste 4b): 1 UE->gNB, 2 gNB->UPF, 3 UPF->gNB, 4 gNB->UE
ipt() { iptables -w -t mangle "$@"; }
trocos_liga() {
  ipt -N P04E 2>/dev/null; ipt -F P04E
  ipt -C OUTPUT -j P04E 2>/dev/null || ipt -I OUTPUT -j P04E
  ipt -A P04E -p udp --dport 4997
  ipt -A P04E -p udp -d "$UPF" --dport 2152
  ipt -A P04E -p udp ! -d "$UPF" --dport 2152
  ipt -A P04E -p udp --sport 4997
}
trocos_desliga() { ipt -D OUTPUT -j P04E 2>/dev/null; ipt -F P04E 2>/dev/null; ipt -X P04E 2>/dev/null; }
mbps() { ipt -L P04E -nvx | awk -v n="$1" -v t="$T" 'NR == n + 2 {printf "%.2f", $2 * 8 / t / 1e6}'; }
linha() { echo "$(date +%s.%3N),$CORE,$*" >>"$CSV"; }   # hora,core,rep,ue,ambr_ul,ambr_dl,teste,valor

ambr_ue11() { # Mbps: muda o UE-AMBR e o Session-AMBR do UE11 no MongoDB do Open5GS
  mongosh --quiet open5gs --eval "
    const a = {uplink: {value: $1, unit: 2}, downlink: {value: $1, unit: 2}};
    db.subscribers.updateOne({imsi: '001010000000011'}, {\$set: {ambr: a, 'slice.0.session.0.ambr': a}})" >/dev/null
}

limpa() {
  trocos_desliga
  for u in "${!PID[@]}"; do kill -INT "${PID[$u]}" 2>/dev/null; done
  kill "${GNBS[@]}" ${SRV:-} ${CAP:-} 2>/dev/null
  wait "${PID[@]}" "${GNBS[@]}" ${SRV:-} ${CAP:-} 2>/dev/null
  [[ ${VARRIDO:-} ]] && sudo -u "$USER_NAME" "$PROJ/scripts/subscritores_guiao.sh" >/dev/null && echo "UE11 reposto (10/20 Mbps)"
  chown "$USER_NAME": "$CSV" "$OUT" "$PCAP" 2>/dev/null
}
trap limpa EXIT
exec > >(tee "$OUT") 2>&1
echo "Estatística do ponto 4: $CORE, N=$N, T=$T s, $(date '+%Y-%m-%d %H:%M:%S'), UERANSIM $(git -C "$UERANSIM" describe --tags --always 2>/dev/null)"
echo "hora,core,rep,ue,ambr_ul,ambr_dl,teste,valor" >"$CSV"
tcpdump -i lo -U -w "$PCAP" 'udp port 8805' >/dev/null 2>&1 &
CAP=$!
sleep 1

liga_gnb gnb1 $GNB-gnb1.yaml && liga_gnb gnb2 $GNB-gnb2.yaml || exit 1
liga_ue ue11 && liga_ue ue12 && liga_ue ue21 || exit 1
iperf3 -s -B "$SRV_IP" >"$LOGS/iperf3-servidor.log" 2>&1 &
SRV=$!
sleep 1

echo "== Latência: $NPING pings por caminho (RTT em ms)"
declare -A CAMINHO=([internet]="ue11 8.8.8.8" [mesmo_gnb]="ue11 ue12" [gnbs_diferentes]="ue12 ue21")
for c in internet mesmo_gnb gnbs_diferentes; do
  read -r de para <<<"${CAMINHO[$c]}"
  [[ $para == ue* ]] && para=${IP[$para]}
  no_ue "$de" ping -c "$NPING" -i 0.2 -W 2 "$para" | grep -oP 'time=\K[0-9.]+' | while read -r rtt; do linha "1,$de,,,rtt_$c,$rtt"; done
  echo "   $c: $(grep -c ",rtt_$c," "$CSV") respostas"
done

echo "== Débito: $N repetições de ${T} s por UE (TCP UL/DL; UDP a 2xAMBR com os troços)"
trocos_liga
for ((r = 1; r <= N; r++)); do
  for u in ue11 ue12 ue21; do
    linha "$r,$u,${UL[$u]},${DL[$u]},tcp_ul,$(debito $u UL tcp)"
    linha "$r,$u,${UL[$u]},${DL[$u]},tcp_dl,$(debito $u DL tcp)"
    ipt -Z P04E; v=$(debito $u UL udp $((2 * UL[$u])))
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_ul_recebido,$v"
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_ul_ue_gnb,$(mbps 1)"
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_ul_gnb_upf,$(mbps 2)"
    ipt -Z P04E; v=$(debito $u DL udp $((2 * DL[$u])))
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_dl_recebido,$v"
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_dl_upf_gnb,$(mbps 3)"
    linha "$r,$u,${UL[$u]},${DL[$u]},udp_dl_gnb_ue,$(mbps 4)"
  done
  echo "   repetição $r/$N feita ($(date +%H:%M:%S))"
done

if [[ ${1:-} == varrimento && $CORE == open5gs ]]; then
  echo "== Varrimento do AMBR do UE11 (UL = DL): ${VARR[*]} Mbps, $NV repetições cada"
  VARRIDO=1
  for x in "${VARR[@]}"; do
    ambr_ue11 "$x"
    desliga_ue ue11 && liga_ue ue11 || exit 1   # a sessão nova lê o AMBR novo (o UDM dá-o no registo e na sessão)
    for ((r = 1; r <= NV; r++)); do
      linha "$r,ue11,$x,$x,varr_tcp_dl,$(debito ue11 DL tcp)"
      ipt -Z P04E; v=$(debito ue11 DL udp $((2 * x)))
      linha "$r,ue11,$x,$x,varr_udp_dl_recebido,$v"
      linha "$r,ue11,$x,$x,varr_udp_dl_upf_gnb,$(mbps 3)"
      linha "$r,ue11,$x,$x,varr_udp_dl_gnb_ue,$(mbps 4)"
    done
    echo "   AMBR $x Mbps feito ($(date +%H:%M:%S))"
  done
fi
trocos_desliga

kill "$CAP" 2>/dev/null; wait "$CAP" 2>/dev/null; CAP=
if command -v tshark >/dev/null; then
  echo "== QER enviados pelo SMF (IP do UE, UL/DL MBR em kbps), por ordem"
  tshark -r "$PCAP" -Y 'pfcp.msg_type == 50' -T fields -e pfcp.ue_ip_addr_ipv4 -e pfcp.ul_mbr -e pfcp.dl_mbr 2>/dev/null | sed 's/^/   /'
fi
echo "Linhas no CSV: $(($(wc -l <"$CSV") - 1))   Resultado em ${CSV#"$PROJ"/}"
