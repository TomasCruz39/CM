#!/usr/bin/env bash
# Captura para o Wireshark com nome normalizado, para parar a captura Ctrl+C
#   ./scripts/capturar.sh [nome do ficheiro]   ex.: p01_registo
# Captura em lo (NGAP, NAS, PFCP, GTP-U, HTTP/2 entre funções) e em ogstun se existir.
# Usa o dumpcap (não precisas de sudo se o user estiver no grupo wireshark (depende como instalarem o wireshark)).
NOME=${1:?uso: $0 <nome>   ex.: p01_registo}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
OUT=$PROJ/evidencias/capturas/$NOME.pcapng
[[ -e $OUT ]] && { echo "Já existe $OUT: escolhe outro nome para não o substituir"; exit 1; }
mkdir -p "$(dirname "$OUT")"

IFS_ARGS=(-i lo)
ip link show ogstun >/dev/null 2>&1 && IFS_ARGS+=(-i ogstun)

echo "A capturar em ${IFS_ARGS[*]} para evidencias/capturas/$NOME.pcapng (Ctrl+C para parar)"
echo "Filtros úteis no Wireshark: ngap   nas-5gs   pfcp   gtp   http2"
exec dumpcap "${IFS_ARGS[@]}" -w "$OUT"
