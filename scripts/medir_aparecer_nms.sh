#!/usr/bin/env bash
# Ponto 5: quanto tempo um UE novo demora a aparecer no NMS depois de se registar.
# Arranca um UE de cada vez, cada um com um IMSI novo (dos subscritores em massa: 101, 102, ...),
# e mede, a contar do arranque do UE:
#   reg  registo concluído        (log do UE: "Initial Registration is successful")
#   pdu  sessão PDU estabelecida  (log do UE: "PDU Session establishment is successful")
#   amf  o IMSI aparece na API do AMF   (http://127.0.0.5:9090/ue-info, sem NMS pelo meio)
#   nms  o IMSI aparece na API que a página RAN do NMS usa (/api/interface-status)
# A página RAN pede essa API de 30 em 30 s, por isso no browser soma-se 0 a 30 s ao "nms".
#
#   ./scripts/medir_aparecer_nms.sh [repetições] [primeiro IMSI]     # por omissão 10 e 001010000000101
# Antes: gNB a correr (aba do gNB) e ./scripts/subscritores_massa.sh mongosh feito.
# Pede a password do sudo e a do NMS (utilizador admin, ou NMS_USER=...). A password do NMS não fica em lado nenhum.
# Cada UE é parado com kill e a sessão fica "fantasma" no SMF: no fim, reiniciar o SMF e a UPF se for preciso.
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

N=${1:-10}
PRIMEIRO=${2:-001010000000101}
NMS=${NMS:-http://localhost:8888}
NMS_USER=${NMS_USER:-admin}
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
UE_CFG=$PROJ/configs/ueransim/cm-ue.yaml
OUT=$PROJ/evidencias/medicoes/p05_tempo_aparecer_nms_$(date +%Y%m%d_%H%M%S).txt
LIMITE=60   # segundos à espera de cada UE

TMP=$(mktemp -d); UE_PID=
trap '[[ -n $UE_PID ]] && kill $UE_PID 2>/dev/null; rm -rf "$TMP"' EXIT

pgrep -x nr-gnb >/dev/null || { echo "O gNB não está a correr: arranca-o primeiro"; exit 1; }

# Login no NMS: a password vai para o curl pelo stdin, não aparece no ps nem fica no disco
read -rsp "Password do NMS ($NMS_USER): " PASS; echo
printf '{"username":"%s","password":"%s"}' "$NMS_USER" "$PASS" |
  curl -s -c "$TMP/cookie" -H 'Content-Type: application/json' --data @- "$NMS/api/auth/login" | grep -q '"success":true' ||
  { echo "Login no NMS falhou"; exit 1; }
unset PASS

agora() { date +%s.%N; }
hora_log() { # hora de uma linha do log do UE ([2026-12-13 14:58:26.535] ...) em segundos epoch
  local l; l=$(grep -m1 "$1" "$2") || return 1
  date -d "$(sed -E 's/^\[([^]]+)\].*/\1/' <<<"$l")" +%s.%N
}
dif() { [[ -n $2 ]] && awk -v a="$1" -v b="$2" 'BEGIN{printf "%.2f", b-a}' || echo "-"; }

# Resumo de uma coluna de tempos (um valor por linha, em segundos; "-" quando o UE não apareceu).
# Exemplo de entrada: 0.23\n0.21\n-\n0.25  ->  deve escrever uma linha com as estatísticas.
resumo() {
  sort -g | awk '
    { total++ } $1 == "-" { next }
    { v[++n] = $1; s += $1 }
    END {
      if (!n) { printf "nenhum apareceu (0/%d)\n", total; exit }
      med = (n % 2) ? v[(n + 1) / 2] : (v[n / 2] + v[n / 2 + 1]) / 2
      printf "média %.2f  mediana %.2f  mín %.2f  máx %.2f  (%d/%d)\n", s / n, med, v[1], v[n], n, total
    }'
}

{
  echo "# Ponto 5: tempo até um UE novo aparecer no NMS   $(date '+%Y-%m-%d %H:%M:%S')"
  echo "# Tempos em segundos, a contar do arranque do nr-ue. A página RAN acrescenta 0 a 30 s ao 'nms' (pede a API de 30 em 30 s)."
  printf "%-4s %-16s %6s %6s %6s %6s %8s\n" rep imsi reg pdu amf nms nms-pdu
} | tee "$OUT"

for ((i = 0; i < N; i++)); do
  IMSI=$(printf "%015d" $((10#$PRIMEIRO + i)))
  LOG=$TMP/ue_$IMSI.log
  T0=$(agora)
  "$UERANSIM/build/nr-ue" -c "$UE_CFG" -i "imsi-$IMSI" >"$LOG" 2>&1 & UE_PID=$!
  T_AMF=; T_NMS=
  while [[ -z $T_AMF || -z $T_NMS ]] && awk -v a="$T0" -v b="$(agora)" -v l=$LIMITE 'BEGIN{exit !(b-a<l)}'; do
    [[ -z $T_AMF ]] && curl -s -m2 http://127.0.0.5:9090/ue-info | grep -q "imsi-$IMSI" && T_AMF=$(agora)
    [[ -z $T_NMS ]] && curl -s -m5 -b "$TMP/cookie" "$NMS/api/interface-status" | grep -q "$IMSI" && T_NMS=$(agora)
    sleep 0.2
  done
  T_REG=$(hora_log "Initial Registration is successful" "$LOG")
  T_PDU=$(hora_log "PDU Session establishment is successful" "$LOG")
  kill $UE_PID 2>/dev/null; wait $UE_PID 2>/dev/null; UE_PID=
  printf "%-4s %-16s %6s %6s %6s %6s %8s\n" $((i + 1)) "$IMSI" \
    "$(dif "$T0" "$T_REG")" "$(dif "$T0" "$T_PDU")" "$(dif "$T0" "$T_AMF")" "$(dif "$T0" "$T_NMS")" \
    "$( [[ -n $T_PDU && -n $T_NMS ]] && dif "$T_PDU" "$T_NMS" || echo -)" | tee -a "$OUT"
  sleep 3
done

{
  echo
  for c in 3:reg 4:pdu 5:amf 6:nms 7:nms-pdu; do
    printf "%-8s " "${c#*:}"
    awk -v k="${c%%:*}" '!/^#/ && $1 ~ /^[0-9]+$/ {print $k}' "$OUT" | resumo
  done
} | tee -a "$OUT"
echo "Gravado em ${OUT#$PROJ/}"
