#!/usr/bin/env bash
# Faz um Open5GS acabado de instalar para estar igual ao estado final do ponto 2 pronto para o estado 3, ou seja:
#- Define PLMN 001/01, TAC 1 e slices 1/010203 e 2/112233 (amf.yaml, nrf.yaml e smf.yaml)
#- E define o subscritor 001010000000001 (o do cm-ue.yaml)
# Guarda antes uma cópia da configuração atual por isso, pode ser corrido várias vezes
# Para executares podes fazer: sudo ./scripts/aplicar_config_ponto2.sh

set -euo pipefail

CFG=${CFG:-/etc/open5gs}
DB=${DB:-open5gs}
SYSTEMCTL=${SYSTEMCTL:-systemctl}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
[[ -w $CFG/amf.yaml ]] || { [[ $EUID -eq 0 ]] && { echo "Não encontro $CFG/amf.yaml: instalaste o Open5GS?"; exit 1; }; exec sudo "$0" "$@"; }

echo "== Cópia da configuração atual"
BK=$CFG/backups/antes_ponto2_$(date +%Y%m%d_%H%M%S)
mkdir -p "$BK"
cp "$CFG"/*.yaml "$BK/"
echo "   $BK"

echo "== Configuração do ponto 2"
for f in amf nrf smf; do
  cat "$PROJ/configs/open5gs/ponto2/$f.yaml" > "$CFG/$f.yaml"
  echo "   $f.yaml"
done

echo "== Subscritor 001010000000001"
mongosh --quiet "$DB" --eval '
  const imsi = "001010000000001";
  const gbps = {uplink: {value: 1, unit: 3}, downlink: {value: 1, unit: 3}};
  if (db.subscribers.countDocuments({imsi}) > 0) print("   já existe, não foi alterado");
  else {
    db.subscribers.insertOne({
      imsi, schema_version: 1,
      security: {k: "465B5CE8B199B49FAA5F0A2EE238A6BC", opc: "E8ED289DEBA952E4283B54E88E6183CA", amf: "8000", sqn: NumberLong("0")},
      ambr: gbps, subscriber_status: 0, operator_determined_barring: 0, network_access_mode: 0,
      subscribed_rau_tau_timer: 12, access_restriction_data: 32,
      slice: [{sst: 1, sd: "010203", default_indicator: true, session: [{
        name: "internet", type: 3, ambr: gbps, pcc_rule: [],
        qos: {index: 9, arp: {priority_level: 8, pre_emption_capability: 1, pre_emption_vulnerability: 1}}
      }]}]
    });
    print("   criado");
  }'

echo "== Restart (NRF e SCP primeiro, AMF no fim)"
$SYSTEMCTL restart open5gs-nrfd open5gs-scpd
sleep 2
for s in ausf udm udr pcf nssf bsf upf smf amf; do $SYSTEMCTL restart "open5gs-${s}d"; done
echo "   feito"
echo
echo "A seguir: cp configs/ueransim/*.yaml ~/UERANSIM/config/, para arrancares o gNB e o UE (cm-gnb.yaml e cm-ue.yaml)"
echo "e depois de arrncares os dois: sudo ./scripts/verificar.sh"
