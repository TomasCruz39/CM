#!/usr/bin/env bash
# Mantém o gNB e o UE ligados: sempre que o AMF reinicia, volta a arrancá-los sozinho.
# Serve para medir o corte de um Apply (ponto 2) sem o tempo de reação de uma pessoa.
#   sudo ./scripts/religar_ran.sh        (Ctrl+C para parar; para também o gNB e o UE)
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
UERANSIM=${UERANSIM:-$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)/UERANSIM}
GNB_CFG=${GNB_CFG:-config/cm-gnb.yaml}
UE_CFG=${UE_CFG:-config/cm-ue.yaml}
LOG=$(mktemp -d)
cd "$UERANSIM" || exit 1
if pgrep -x nr-gnb >/dev/null || pgrep -x nr-ue >/dev/null; then
  echo "Já há um gNB ou um UE a correr: para-os primeiro (Ctrl+C nos terminais deles)"; exit 1
fi

G=; U=
msg()    { echo "$(date +%T.%1N) $*"; }
pid_amf(){ systemctl show -p MainPID --value open5gs-amfd; }
parar()  { [[ -n $U ]] && kill "$U" 2>/dev/null && wait "$U" 2>/dev/null; [[ -n $G ]] && kill "$G" 2>/dev/null && wait "$G" 2>/dev/null; U=; G=; }
trap 'parar; rm -rf "$LOG"; echo; msg "parado"; exit' INT TERM

ligar() {  # tenta até o AMF aceitar o gNB; só depois arranca o UE
  while :; do
    AMF=$(pid_amf)
    build/nr-gnb -c "$GNB_CFG" > "$LOG/gnb" 2>&1 & G=$!
    for _ in {1..40}; do
      grep -q "NG Setup procedure is successful" "$LOG/gnb" && break 2
      grep -q "could not connect" "$LOG/gnb" && break   # o AMF ainda não está à escuta: tenta já outra vez
      sleep 0.05
    done
    parar
  done
  msg "gNB ligado ao AMF (PID $AMF)"
  build/nr-ue -c "$UE_CFG" > "$LOG/ue" 2>&1 & U=$!
  for _ in {1..100}; do
    grep -q "TUN interface" "$LOG/ue" && { msg "UE ligado"; return; }
    sleep 0.1
  done
  msg "o UE não ligou em 10 s:"; tail -n 3 "$LOG/ue"
}

ligar
while :; do
  if [[ $(pid_amf) != "$AMF" ]]; then msg "o AMF reiniciou: a religar"; parar; ligar; fi
  sleep 0.1
done
