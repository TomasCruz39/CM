#!/usr/bin/env bash
# Extra do ponto 9: uma UPF por slice.
# O slice 2/112233 passa a ter o seu SMF (SMF2, 127.0.0.24) e a sua UPF (UPF2, 127.0.0.27, pool 10.46.0.0/16 na ogstun2).
# O SMF original fica só com o slice 1/010203 e a UPF original.
# Porquê um SMF por slice: o Open5GS só escolhe a UPF por DNN, TAC ou célula (ver o smf.yaml original), nunca por slice.
# O slice entra na escolha do SMF: o NRF devolve o SMF que anuncia aquele S-NSSAI.
#   sudo ./scripts/upf_por_slice.sh ligar
#   sudo ./scripts/upf_por_slice.sh desligar     # volta ao smf.yaml do ponto 2 e apaga o SMF2, a UPF2 e a ogstun2
# O AMF é reiniciado: depois arrancar outra vez os gNBs e os UEs.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"
ACAO=${1:?uso: $0 ligar|desligar}

PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=/etc/open5gs
NET=/etc/systemd/network/99-open5gs-ogstun2
UNIT=/etc/systemd/system/open5gs
REGRAS=("nat POSTROUTING -s 10.46.0.0/16 ! -o ogstun2 -j MASQUERADE" "filter FORWARD -i ogstun2 -j ACCEPT" "filter FORWARD -o ogstun2 -j ACCEPT")

regra() { # -I|-D "tabela cadeia resto"
  local t c r; read -r t c r <<<"$2"
  if [[ $1 == -I ]]; then iptables -t "$t" -C "$c" $r 2>/dev/null || iptables -t "$t" -I "$c" $r
  else iptables -t "$t" -D "$c" $r 2>/dev/null || true; fi
}
unidade() { # smf2|upf2: cópia da unit do pacote com o outro ficheiro de configuração
  sed -e "s|^Description=.*|Description=Open5GS ${1^^} (extra do ponto 9)|" -e "s|-c $CFG/[a-z]*\.yaml|-c $CFG/$1.yaml|" \
    "/lib/systemd/system/open5gs-${1%2}d.service" >"$UNIT-${1}d.service"
}
reinicia_core() {
  systemctl restart open5gs-smfd
  sleep 1
  systemctl restart open5gs-amfd
  sleep 3
}

if [[ $ACAO == ligar ]]; then
  BK=$CFG/backups/antes_ponto9_$(date +%Y%m%d_%H%M%S)
  mkdir -p "$BK" && cp "$CFG"/*.yaml "$BK/"
  echo "== Cópia da configuração atual em $BK"

  echo "== smf.yaml (só slice 1), smf2.yaml e upf2.yaml"
  for f in smf smf2 upf2; do cat "$PROJ/configs/open5gs/ponto9/$f.yaml" >"$CFG/$f.yaml"; done

  echo "== ogstun2 com 10.46.0.1/16 (systemd-networkd, como a ogstun do pacote)"
  printf '[NetDev]\nName=ogstun2\nKind=tun\n' >"$NET.netdev"
  printf '[Match]\nName=ogstun2\n\n[Network]\nAddress=10.46.0.1/16\nConfigureWithoutCarrier=yes\n\n[Route]\nGateway=0.0.0.0\nDestination=10.46.0.0/16\n\n[Link]\nMTUBytes=1400\nRequiredForOnline=false\n' >"$NET.network"
  networkctl reload

  echo "== NAT e FORWARD para 10.46.0.0/16"
  for r in "${REGRAS[@]}"; do regra -I "$r"; done
  netfilter-persistent save >/dev/null 2>&1 || echo "   AVISO: regras não guardadas (falta o iptables-persistent)"

  echo "== Serviços open5gs-upf2d e open5gs-smf2d"
  unidade upf2 && unidade smf2
  systemctl daemon-reload
  systemctl enable --now open5gs-upf2d
  for _ in $(seq 50); do ip -4 addr show ogstun2 2>/dev/null | grep -q '10.46.0.1/' && break; sleep 0.2; done
  systemctl enable --now open5gs-smf2d
  reinicia_core
  for s in upf2 smf2; do
    systemctl is-active --quiet open5gs-${s}d || { echo "   open5gs-${s}d não arrancou:"; tail -5 /var/log/open5gs/$s.log; exit 1; }
  done
else
  echo "== Parar e apagar o SMF2 e a UPF2"
  systemctl disable --now open5gs-smf2d open5gs-upf2d 2>/dev/null || true
  rm -f "$UNIT-smf2d.service" "$UNIT-upf2d.service"
  systemctl daemon-reload
  rm -f "$CFG/smf2.yaml" "$CFG/upf2.yaml"
  cat "$PROJ/configs/open5gs/ponto2/smf.yaml" >"$CFG/smf.yaml"
  echo "== Apagar a ogstun2 e as regras de 10.46.0.0/16"
  rm -f "$NET.netdev" "$NET.network"
  networkctl reload
  ip link delete ogstun2 2>/dev/null || true
  for r in "${REGRAS[@]}"; do regra -D "$r"; done
  netfilter-persistent save >/dev/null 2>&1 || true
  reinicia_core
fi

echo "== Estado"
for s in smf smf2 upf upf2 amf; do printf "   %-5s %s\n" "$s" "$(systemctl is-active open5gs-${s}d 2>/dev/null)"; done
ip -4 -br addr show ogstun2 2>/dev/null | sed 's/^/   /' || true
if [[ $ACAO == ligar ]]; then
  grep -hE "PFCP associated|ERROR|FATAL" /var/log/open5gs/smf2.log 2>/dev/null | tail -3 | sed 's/^/   smf2.log: /' || true
fi
echo "Feito. Arranca outra vez os gNBs e os UEs (o AMF foi reiniciado)."
