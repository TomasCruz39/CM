#!/usr/bin/env bash
# Ping contínuo pelo UE; ao carregar em Ctrl+C mostra quanto tempo o tráfego esteve cortado.
# Usar durante um Apply do NMS (ponto 2.4) ou ao parar funções (ponto 6).
# Continua a medir mesmo que o UE seja reiniciado (o namespace dele é recriado).
#
#   ./scripts/medir_corte.sh [nome] [destino]
#   ./scripts/medir_corte.sh p02_apply          # UE -> 8.8.8.8 (pede a password do sudo)
# Para cortes curtos: ping mais frequente e limiar mais baixo (em segundos)
#   INTERVALO=0.05 LIMIAR=0.3 ./scripts/medir_corte.sh p02_corte_B_amf 10.45.0.1
NOME=${1:-corte_$(date +%Y%m%d_%H%M%S)}
DEST=${2:-8.8.8.8}
INTERVALO=${INTERVALO:-0.2}
LIMIAR=${LIMIAR:-1}
NSDIR=${NSDIR:-/run/netns}
ls "$NSDIR" 2>/dev/null | grep -q '^ueransim-' || { echo "O UE não está ligado (nenhum namespace ueransim-* em $NSDIR)"; exit 1; }
PROJ=$(cd "$(dirname "$0")/.." && pwd)
OUT=$PROJ/evidencias/medicoes/$NOME.txt
[[ -e $OUT ]] && { echo "Já existe $OUT: escolhe outro nome para não o substituir"; exit 1; }
mkdir -p "$(dirname "$OUT")"
sudo -v || exit 1

echo "Ping de $INTERVALO em $INTERVALO s pelo UE para $DEST (conta cortes acima de $LIMIAR s), a gravar em evidencias/medicoes/$NOME.txt"
echo "Faz o Apply (ou a falha) e, quando o ping voltar, carrega em Ctrl+C."
trap ':' INT
sudo bash -c '
  P=; trap exit INT TERM; trap "[[ -n \$P ]] && kill \$P 2>/dev/null" EXIT
  while :; do
    ns=$(ls "$1" 2>/dev/null | grep "^ueransim-" | head -n 1)
    id=$(stat -Lc %i "$1/$ns" 2>/dev/null)
    if [[ -z $ns || -z $id ]]; then sleep 0.05; continue; fi
    echo "# $(date +%T) ping no namespace $ns"
    ip netns exec "$ns" ping -D -O -i "$3" -W 1 "$2" 2>&1 & P=$!
    while kill -0 $P 2>/dev/null && [[ $(stat -Lc %i "$1/$ns" 2>/dev/null) == "$id" ]]; do sleep 0.05; done
    kill $P 2>/dev/null; wait $P 2>/dev/null; P=
    sleep 0.05
  done' _ "$NSDIR" "$DEST" "$INTERVALO" | tee -i "$OUT"
trap - INT

echo
python3 -I - "$OUT" "$LIMIAR" <<'PY' | tee -a "$OUT"
import re, sys
from datetime import datetime
L = open(sys.argv[1]).read().splitlines()
limiar = float(sys.argv[2])
ts = [float(m.group(1)) for l in L if (m := re.match(r'\[(\d+\.\d+)\].*bytes from', l))]
if len(ts) < 2:
    print("Sem respostas suficientes para medir."); sys.exit()
h = lambda t: datetime.fromtimestamp(t).strftime('%H:%M:%S.%f')[:-4]
cortes = [(a, b) for a, b in zip(ts, ts[1:]) if b - a > limiar]
print("== Resultado")
print(f"respostas recebidas: {len(ts)}, entre {h(ts[0])} e {h(ts[-1])}")
print(f"maior intervalo sem resposta: {max(b - a for a, b in zip(ts, ts[1:])):.2f} s")
for a, b in cortes:
    print(f"corte de {b - a:.2f} s: das {h(a)} às {h(b)}")
if not cortes: print(f"sem cortes acima de {limiar:g} s")
PY
