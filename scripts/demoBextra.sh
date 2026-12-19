#!/usr/bin/env bash
# Como o demoB.sh, mas com o extra do ponto 9 ligado (UPF por slice) e o UE12 no slice 2.
# No NMS, o UE12 desaparece da página RAN (o gNB1 diz "2 connected", mas só lista o UE11).
# Enter desliga os UEs e os gNBs, e depois o extra (volta ao estado normal).
#   sudo ./scripts/demoBextra.sh
set -u
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
D=$(dirname "$0")
pgrep -x 'nr-gnb|nr-ue' >/dev/null && { echo "Já há um nr-gnb ou nr-ue a correr: carrega Enter no demoB.sh primeiro"; exit 1; }
trap '"$D/upf_por_slice.sh" desligar' EXIT
"$D/upf_por_slice.sh" ligar || exit 1
UE12=ue12-sl2 "$D/demoB.sh"
