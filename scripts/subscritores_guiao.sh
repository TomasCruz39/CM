#!/usr/bin/env bash
# Cria (ou repõe) os três subscritores do guião no MongoDB, com a tabela do ponto 3:
#   UE11  001010000000011  slice 1/010203            AMBR UL/DL 10/20 Mbps
#   UE12  001010000000012  slices 1/010203 e 2/112233 AMBR UL/DL 100/200 Mbps
#   UE21  001010000000021  slice 1/010203            AMBR UL/DL 1/2 Mbps
# DNN internet e 5QI 9 em todos. O AMBR vai para o UE-AMBR e para o Session-AMBR de cada slice.
# Serve para pôr a rede no estado certo depressa: no ponto 3 o objetivo é criá-los também pelo NMS.
#   ./scripts/subscritores_guiao.sh
set -euo pipefail
DB=${DB:-open5gs}

mongosh --quiet "$DB" --eval '
  const mbps = (ul, dl) => ({uplink: {value: ul, unit: 2}, downlink: {value: dl, unit: 2}});  // unit 2 = Mbps
  const slice = (sst, sd, ambr, def) => ({sst, sd, default_indicator: def, session: [{
    name: "internet", type: 3, ambr, pcc_rule: [],
    qos: {index: 9, arp: {priority_level: 8, pre_emption_capability: 1, pre_emption_vulnerability: 1}}
  }]});
  const ues = [
    {nome: "UE11", imsi: "001010000000011", ambr: mbps(10, 20),   slices: [[1, "010203"]]},
    {nome: "UE12", imsi: "001010000000012", ambr: mbps(100, 200), slices: [[1, "010203"], [2, "112233"]]},
    {nome: "UE21", imsi: "001010000000021", ambr: mbps(1, 2),     slices: [[1, "010203"]]},
  ];
  for (const u of ues) {
    const doc = {
      imsi: u.imsi, schema_version: 1,
      security: {k: "465B5CE8B199B49FAA5F0A2EE238A6BC", opc: "E8ED289DEBA952E4283B54E88E6183CA", amf: "8000", sqn: NumberLong("0")},
      ambr: u.ambr, subscriber_status: 0, operator_determined_barring: 0, network_access_mode: 0,
      subscribed_rau_tau_timer: 12, access_restriction_data: 32,
      slice: u.slices.map(([sst, sd], i) => slice(sst, sd, u.ambr, i === 0)),
    };
    const r = db.subscribers.replaceOne({imsi: u.imsi}, doc, {upsert: true});
    print(`   ${u.nome} ${u.imsi}: ${r.upsertedCount ? "criado" : "reposto"}`);
  }'
