#!/usr/bin/env bash
# Liga a topologia do ponto 4 (2 gNBs e 3 UEs) sem testes, para mostrar no NMS. Enter desliga tudo.
#   sudo ./scripts/demoB.sh
set -u
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
B=${UERANSIM:-$USER_HOME/UERANSIM}/build
CFG=$(cd "$(dirname "$0")/.." && pwd)/configs/ueransim
LOGS=$(mktemp -d /tmp/demo.XXXXXX)
pgrep -x 'nr-gnb|nr-ue' >/dev/null && { echo "Já há um nr-gnb ou nr-ue a correr: pára-os primeiro"; exit 1; }
PIDS=()
trap 'kill -INT "${PIDS[@]}" 2>/dev/null; wait; echo "Desligado"' EXIT

ng_ok() { grep -q "NG Setup procedure is successful" "$LOGS/$1.log"; }
for g in gnb1 gnb2; do
  for t in 1 2 3; do   # logo a seguir a um reinício do AMF, o nr-gnb pode abortar: tenta outra vez
    "$B/nr-gnb" -c "$CFG/p04-$g.yaml" >"$LOGS/$g.log" 2>&1 & p=$!
    for i in {1..30}; do ng_ok "$g" || ! kill -0 "$p" 2>/dev/null && break; sleep 0.5; done
    ng_ok "$g" && { PIDS+=($p); break; }
    kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; echo "$g: NG Setup falhou (tentativa $t)"; sleep 3
  done
  ng_ok "$g" || { echo "$g não liga ao AMF: vê se o open5gs-amfd está active"; exit 1; }
done
for u in ue11 ${UE12:-ue12-sl1} ue21; do   # UE12=ue12-sl2 põe o UE12 no slice 2
  "$B/nr-ue" -c "$CFG/p04-$u.yaml" >"$LOGS/$u.log" 2>&1 & PIDS+=($!)
done
for i in {1..60}; do [[ $(ls /run/netns 2>/dev/null | grep -c ueransim) -ge 3 ]] && break; sleep 1; done
for n in $(ls /run/netns | grep ueransim); do
  echo "$n: $(ip netns exec "$n" ip -4 -o addr show uesimtun0 | awk '{print $4}')"
done
read -rp ">> Tudo ligado (ver o NMS). Enter para desligar " _
