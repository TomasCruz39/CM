#!/usr/bin/env bash
# Reinicia o core à mão, N vezes seguidas, para comparar com o Apply do NMS (ponto 2).
#   sudo ./scripts/reiniciar_core.sh amf [n]   condição B: só o AMF
#   sudo ./scripts/reiniciar_core.sh 5g  [n]   condição C: a ordem e as pausas do NMS, sem as funções 4G
# Precisa do religar_ran.sh e do medir_corte.sh a correr noutros terminais.
# A ordem e as pausas são as do NMS (service-status.ts e apply-config.ts, commit 2d4dbeb).
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
COND=${1:-}; N=${2:-10}
case $COND in
  amf) PLANO="open5gs-amfd:0" ;;
  5g)  PLANO="mongod:2 open5gs-nrfd:3 open5gs-scpd:3 open5gs-ausfd:2 open5gs-udmd:2 open5gs-udrd:2 open5gs-pcfd:2
              open5gs-nssfd:2 open5gs-bsfd:2 open5gs-seppd:2 open5gs-upfd:2 open5gs-smfd:4 open5gs-amfd:2" ;;
  *) sed -n '2,6s/^# \?//p' "$0"; exit 1 ;;
esac
[[ $N =~ ^[1-9][0-9]*$ ]] || { echo "n inválido: $N"; exit 1; }
pgrep -f 'religar_ran\.sh' >/dev/null || { echo "O religar_ran.sh não está a correr: abre-o primeiro noutro terminal"; exit 1; }
pgrep -f 'medir_corte\.sh' >/dev/null || { echo "O medir_corte.sh não está a correr: abre-o primeiro noutro terminal"; exit 1; }

msg() { echo "$(date +%T.%2N) $*"; }
esperar_ue() {  # o UE tem de estar a responder durante 3 s seguidos antes da repetição seguinte
  local ok=0 ns
  for _ in {1..60}; do
    ns=$(ls /run/netns 2>/dev/null | grep '^ueransim-' | head -n 1)
    if [[ -n $ns ]] && ip netns exec "$ns" ping -c 1 -W 1 10.45.0.1 >/dev/null 2>&1; then
      ok=$((ok + 1)); [[ $ok -ge 3 ]] && return 0
    else ok=0; fi
    sleep 1
  done
  return 1
}

for ((i = 1; i <= N; i++)); do
  esperar_ue || { msg "o UE não voltou a ter rede em 60 s: parei na repetição $i"; exit 1; }
  sleep "$((RANDOM % 4 + 3)).$((RANDOM % 10))"     # pausa variável entre repetições
  t0=$(date +%s.%N)
  for passo in $PLANO; do
    systemctl restart "${passo%:*}" || { msg "falhou o restart de ${passo%:*}: parei na repetição $i"; exit 1; }
    sleep "${passo#*:}"
  done
  msg "repetição $i/$N ($COND) feita em $(echo "$(date +%s.%N) - $t0" | LC_ALL=C awk '{printf "%.2f", $1 - $3}') s"
done
esperar_ue && msg "acabou, e o UE tem rede: Ctrl+C no medir_corte.sh" || msg "acabou, mas o UE ficou sem rede"
