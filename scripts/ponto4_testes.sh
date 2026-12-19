#!/usr/bin/env bash
# Ponto 4: arranca os 2 gNBs e os 3 UEs do guião, corre os testes do guião e guarda tudo em
# evidencias/medicoes/p04_testes_<data>.txt, com o PFCP em evidencias/capturas/p04_pfcp_<data>.pcap. No fim pára os UEs e os gNBs.
#   sudo ./scripts/ponto4_testes.sh
#   sudo PAUSA=1 ./scripts/ponto4_testes.sh   # espera por Enter antes de mudar o UE12 de slice e antes de desligar (screenshots do NMS)
#   sudo T=5 ./scripts/ponto4_testes.sh       # duração de cada iperf3 em segundos (por omissão 10)
#   sudo CORE=free5gc ./scripts/ponto4_testes.sh   # os mesmos testes no Free5GC (antes: ./scripts/free5gc.sh ligar e subscritores)
# Antes: ./scripts/subscritores_guiao.sh e os gNB/UE do README parados (este script arranca os seus).
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

USER_NAME=${SUDO_USER:-$USER}
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
T=${T:-10}
CORE=${CORE:-open5gs}
if [[ $CORE == free5gc ]]; then
  # A UPF do Free5GC não tem IP na upfgtp: o servidor do iperf3 fica no IP da VM, que a UPF alcança pelo encaminhamento do kernel
  GNB=f5gc UPF=127.0.0.8 SRV_IP=$(ip -4 -o route get 8.8.8.8 | grep -oP 'src \K\S+') PREF=p04_free5gc_testes
  VERSAO="Free5GC $(git -C "$USER_HOME/dl/free5gc" describe --tags 2>/dev/null)"
else
  GNB=p04 UPF=127.0.0.7 SRV_IP=10.45.0.1 PREF=p04_testes
  VERSAO=$(open5gs-amfd -v 2>&1 | head -1)
fi
LOGS=$(mktemp -d /tmp/p04.XXXXXX)        # logs do gNB e dos UEs (ficam fora do repositório)
DATA=$(date +%Y%m%d_%H%M%S)
OUT=$PROJ/evidencias/medicoes/${PREF}_$DATA.txt
PCAP=$PROJ/evidencias/capturas/${PREF%_testes}_pfcp_$DATA.pcap   # PFCP entre o SMF e a UPF: o QER com o MBR de cada sessão
mkdir -p "$(dirname "$OUT")" "$(dirname "$PCAP")"

pgrep -x 'nr-gnb|nr-ue' >/dev/null && { echo "Já há um nr-gnb ou nr-ue a correr: pára-os primeiro (Ctrl+C)"; exit 1; }
command -v iperf3 >/dev/null || { echo "Falta o iperf3 (sudo apt install iperf3)"; exit 1; }

declare -A FICH=([ue11]=p04-ue11.yaml [ue12]=p04-ue12-sl1.yaml [ue21]=p04-ue21.yaml)
declare -A IMSI=([ue11]=001010000000011 [ue12]=001010000000012 [ue21]=001010000000021)
declare -A PID NS IP QUEM   # QUEM: IP -> UE, para ler os QER no fim
GNBS=()

titulo() { printf "\n== %s\n" "$*"; }
espera() { # segundos condição...: repete a condição até dar certo
  local s=$1; shift
  for ((i = 0; i < s * 5; i++)); do "$@" && return 0; sleep 0.2; done; return 1
}
ns_de() { ls /run/netns 2>/dev/null | grep -m1 "${IMSI[$1]}"; }
ip_de() { ip netns exec "$1" ip -4 -o addr show uesimtun0 2>/dev/null | awk '{print $4}' | cut -d/ -f1; }
no_ue() { local u=$1; shift; ip netns exec "${NS[$u]}" "$@"; }
tem_ip() { NS[$1]=$(ns_de "$1"); [[ -n ${NS[$1]} ]] && IP[$1]=$(ip_de "${NS[$1]}") && [[ -n ${IP[$1]} ]]; }

liga_gnb() { # nome ficheiro
  "$UERANSIM/build/nr-gnb" -c "$CFG/$2" >"$LOGS/$1.log" 2>&1 &
  GNBS+=($!)
  if espera 15 grep -q "NG Setup procedure is successful" "$LOGS/$1.log"; then echo "$1 ($2): NG Setup OK"
  else echo "$1 ($2): NG Setup FALHOU"; tail -5 "$LOGS/$1.log"; return 1; fi
}
liga_ue() { # ue [ficheiro]
  local u=$1 f=${2:-${FICH[$1]}}
  "$UERANSIM/build/nr-ue" -c "$CFG/$f" >"$LOGS/$u-$f.log" 2>&1 &
  PID[$u]=$!
  if espera 30 tem_ip "$u"; then echo "$u ($f): IMSI ${IMSI[$u]}, IP ${IP[$u]}, namespace ${NS[$u]}"; QUEM[${IP[$u]}]="$u ($f)"
  else echo "$u ($f): não ficou com IP"; tail -8 "$LOGS/$u-$f.log"; return 1; fi
}
desliga_ue() {
  local u=$1 ns=${NS[$1]}
  kill -INT "${PID[$u]}" 2>/dev/null; wait "${PID[$u]}" 2>/dev/null
  espera 10 bash -c "! ls /run/netns 2>/dev/null | grep -qx '$ns'" || ip netns delete "$ns" 2>/dev/null
}
caminho() { # ue destino: 3 pings e os pacotes GTP-U entre os gNBs e a UPF (em lo) que eles geram
  timeout 8 tcpdump -lnni lo -c 12 'udp port 2152' >"$LOGS/gtp.txt" 2>/dev/null &
  local tp=$!
  sleep 1
  no_ue "$1" ping -c 3 -i 0.5 -W 2 "$2" | grep -E "bytes from|packet loss"
  wait $tp
  echo "-- GTP-U visto em lo (127.0.0.1 = gNB1, 127.0.0.30 = gNB2, $UPF = UPF, 127.0.0.27 = UPF2 do extra do ponto 9):"
  sed -E 's/^[0-9:.]+ IP //' "$LOGS/gtp.txt"
}
debito() { # ue sentido(UL|DL) proto(tcp|udp) [Mbps oferecidos em UDP]: imprime o débito medido no recetor
  local a=(-c "$SRV_IP" -B "${IP[$1]}" -t "$T" -f m)
  [[ $2 == DL ]] && a+=(-R)
  [[ $3 == udp ]] && a+=(-u -b "${4}M")
  local r; r=$(no_ue "$1" timeout $((T + 15)) iperf3 "${a[@]}" 2>&1 | grep receiver | tail -1)
  [[ -n $r ]] || { echo "erro"; return; }
  echo "$(grep -oE '[0-9.]+ Mbits/sec' <<<"$r")$(grep -oE '\([0-9.e+-]+%\)' <<<"$r" | sed 's/^/ perda /')"
}
# Contadores do kernel por troço (em lo), para saber quem corta o excesso: o gNB do UERANSIM também aplica o AMBR
ipt() { iptables -w -t mangle "$@"; }
trocos_liga() {
  ipt -N P04 2>/dev/null; ipt -F P04
  ipt -C OUTPUT -j P04 2>/dev/null || ipt -I OUTPUT -j P04
  ipt -A P04 -p udp --dport 4997                  # 1: UE -> gNB  (rádio simulado, RLS)
  ipt -A P04 -p udp -d "$UPF" --dport 2152        # 2: gNB -> UPF (N3, GTP-U)
  ipt -A P04 -p udp ! -d "$UPF" --dport 2152      # 3: UPF -> gNB (N3, GTP-U); pelo destino, porque a UPF do Free5GC envia com origem 127.0.0.1
  ipt -A P04 -p udp --sport 4997                  # 4: gNB -> UE  (rádio simulado, RLS)
}
trocos_desliga() { ipt -D OUTPUT -j P04 2>/dev/null; ipt -F P04 2>/dev/null; ipt -X P04 2>/dev/null; }
mbps() { ipt -L P04 -nvx | awk -v n="$1" -v t="$T" 'NR == n + 2 {printf "%.1f", $2 * 8 / t / 1e6}'; }  # Mbps da regra n

limpa() {
  trocos_desliga
  for u in "${!PID[@]}"; do kill -INT "${PID[$u]}" 2>/dev/null; done
  kill "${GNBS[@]}" ${SRV:-} ${CAP:-} 2>/dev/null
  wait "${PID[@]}" "${GNBS[@]}" ${SRV:-} ${CAP:-} 2>/dev/null   # sem argumentos, o wait também esperava pelo tee
  chown "$USER_NAME": "$OUT" "$PCAP" 2>/dev/null
}
trap limpa EXIT
pausa() { [[ -n ${PAUSA:-} ]] && read -rp ">> $* Enter para continuar " _ </dev/tty; }

exec > >(tee "$OUT") 2>&1
echo "Ponto 4: topologia do guião   $(date '+%Y-%m-%d %H:%M:%S')   $VERSAO   UERANSIM $(git -C "$UERANSIM" describe --tags --always 2>/dev/null)"

titulo "Subscritores no MongoDB (AMBR UL/DL e slices)"
if [[ $CORE == free5gc ]]; then
  mongosh --quiet free5gc --eval '
    db.getCollection("subscriptionData.provisionedData.amData").find({ueId: /^imsi-0010100000000(11|12|21)$/}).forEach(s =>
      print(`   ${s.ueId}  UE-AMBR ${s.subscribedUeAmbr.uplink}/${s.subscribedUeAmbr.downlink}  slices ${[...s.nssai.defaultSingleNssais, ...(s.nssai.singleNssais || [])].map(x => x.sst + "/" + x.sd).join(" e ")}`))'
else
  mongosh --quiet open5gs --eval '
    const u = {0: "bps", 1: "Kbps", 2: "Mbps", 3: "Gbps"};
    db.subscribers.find({imsi: {$in: ["001010000000011", "001010000000012", "001010000000021"]}}).forEach(s =>
      print(`   ${s.imsi}  ${s.ambr.uplink.value}/${s.ambr.downlink.value} ${u[s.ambr.downlink.unit]}  slices ${s.slice.map(x => x.sst + "/" + x.sd).join(" e ")}`))'
fi

tcpdump -i lo -U -w "$PCAP" 'udp port 8805' >/dev/null 2>&1 &
CAP=$!
sleep 1

titulo "gNBs"
liga_gnb gnb1 $GNB-gnb1.yaml && liga_gnb gnb2 $GNB-gnb2.yaml || exit 1

titulo "UEs (UE11 e UE12 no gNB1, UE21 no gNB2)"
liga_ue ue11 && liga_ue ue12 && liga_ue ue21 || exit 1
echo "UEs ligados a cada gNB (nr-cli ... ue-count):"
for g in $("$UERANSIM/build/nr-cli" --dump | grep gnb); do echo "   $g: $("$UERANSIM/build/nr-cli" "$g" -e ue-count)"; done

titulo "1. UE11 -> internet (8.8.8.8)"
no_ue ue11 ping -c 3 -W 2 8.8.8.8 | grep -E "bytes from|packet loss"

titulo "2. UE11 -> UE12 (${IP[ue12]}), os dois no gNB1"
caminho ue11 "${IP[ue12]}"

titulo "3. UE12 -> UE21 (${IP[ue21]}), gNBs diferentes"
caminho ue12 "${IP[ue21]}"

titulo "4. Débito por UE (iperf3 de ${T} s contra $SRV_IP, servidor na VM)"
iperf3 -s -B "$SRV_IP" >"$LOGS/iperf3-servidor.log" 2>&1 &
SRV=$!
sleep 1
declare -A UL=([ue11]=10 [ue12]=100 [ue21]=1) DL=([ue11]=20 [ue12]=200 [ue21]=2)
printf "%-5s %-14s %-24s %-24s %-34s %-34s\n" UE "AMBR UL/DL" "TCP UL" "TCP DL" "UDP UL (2xAMBR oferecido)" "UDP DL (2xAMBR oferecido)"
for u in ue11 ue12 ue21; do
  printf "%-5s %-14s %-24s %-24s %-34s %-34s\n" "$u" "${UL[$u]}/${DL[$u]} Mbps" \
    "$(debito $u UL tcp)" "$(debito $u DL tcp)" \
    "$(debito $u UL udp $((2 * UL[$u])))" "$(debito $u DL udp $((2 * DL[$u])))"
done

titulo "4b. Quem corta o excesso? UDP a 2xAMBR, Mbps medidos em cada troço (contadores do kernel)"
echo "Uplink:   UE -> gNB (rádio) -> UPF (N3) -> servidor.   Downlink: servidor -> UPF -> gNB (N3) -> UE (rádio)."
echo "Se no downlink a UPF mandar ao gNB mais do que o AMBR, quem limita é o gNB do UERANSIM e não a UPF."
trocos_liga
printf "%-5s %-8s %-6s %-10s %-14s %-14s %-14s %-14s %s\n" UE sentido AMBR oferecido "UE->gNB" "gNB->UPF" "UPF->gNB" "gNB->UE" "recebido"
for u in ue11 ue12 ue21; do
  for s in UL DL; do
    if [[ $s == UL ]]; then a=${UL[$u]}; else a=${DL[$u]}; fi
    ipt -Z P04
    r=$(debito $u $s udp $((2 * a)))
    printf "%-5s %-8s %-6s %-10s %-14s %-14s %-14s %-14s %s\n" "$u" "$s" "$a" "$((2 * a))" "$(mbps 1)" "$(mbps 2)" "$(mbps 3)" "$(mbps 4)" "$r"
  done
done
trocos_desliga

pausa "Screenshot da página RAN do NMS com os 3 UEs."

titulo "5. UE12 muda do slice 1/010203 para o 2/112233"
ANTES=${IP[ue12]}
desliga_ue ue12
liga_ue ue12 p04-ue12-sl2.yaml || exit 1
echo "IP do UE12: $ANTES no slice 1  ->  ${IP[ue12]} no slice 2"
echo "UE12 no slice 2 -> internet (por que UPF sai?):"
caminho ue12 8.8.8.8

titulo "6. UE11 (slice 1) -> UE12 (slice 2, ${IP[ue12]})"
caminho ue11 "${IP[ue12]}"

pausa "Screenshot do NMS com o UE12 no slice 2."

titulo "7. PFCP: o Session-AMBR que o SMF manda à UPF (Create QER no Session Establishment, MBR em kbps)"
kill "$CAP" 2>/dev/null; wait "$CAP" 2>/dev/null; CAP=
echo "Captura: ${PCAP#"$PROJ"/}"
if command -v tshark >/dev/null; then
  printf "%-12s %-24s %-10s %s\n" "IP do UE" UE "UL MBR" "DL MBR"
  tshark -r "$PCAP" -Y 'pfcp.msg_type == 50' -T fields -e pfcp.ue_ip_addr_ipv4 -e pfcp.ul_mbr -e pfcp.dl_mbr 2>/dev/null |
    while IFS=$'\t' read -r ip ul dl; do
      ip=${ip%%,*}
      printf "%-12s %-24s %-10s %s\n" "$ip" "${QUEM[$ip]:-?}" "${ul:-sem MBR}" "${dl:-sem MBR}"
    done
else
  echo "(sem tshark: abrir a captura no Wireshark e ver o Create QER do PFCP Session Establishment Request)"
fi

echo
echo "Resultado em ${OUT#"$PROJ"/}   (logs do gNB e dos UEs em $LOGS)"
