#!/usr/bin/env bash
# Cria N subscritores com IMSIs seguidos e mede quanto tempo demorou (ponto 3; os mesmos IMSIs servem o ponto 7).
# Todos com a K/OPc do README, slice 1/010203, DNN internet e AMBR 1 Gbps.
#   ./scripts/subscritores_massa.sh dbctl   [N] [primeiro]   # um open5gs-dbctl por subscritor (o método da documentação)
#   ./scripts/subscritores_massa.sh mongosh [N] [primeiro]   # um só insertMany no MongoDB
#   ./scripts/subscritores_massa.sh contar  [N] [primeiro]
#   ./scripts/subscritores_massa.sh apagar  [N] [primeiro]   # apagar entre métodos: o MongoDB aceita IMSIs repetidos
# Por omissão N=100 e primeiro=001010000000101 (até ...200). O tempo fica em evidencias/medicoes/p03_tempo_subscritores.txt.
# O dbctl tira-se do repositório do Open5GS (não vem no pacote):
#   wget -O ~/open5gs-dbctl https://raw.githubusercontent.com/open5gs/open5gs/main/misc/db/open5gs-dbctl && chmod +x ~/open5gs-dbctl
set -euo pipefail
MET=${1:?uso: $0 dbctl|mongosh|contar|apagar [N] [primeiro]}
N=${2:-100}
PRIMEIRO=${3:-001010000000101}
DB=${DB:-open5gs}
DBCTL=${DBCTL:-$HOME/open5gs-dbctl}
K=465B5CE8B199B49FAA5F0A2EE238A6BC
OPC=E8ED289DEBA952E4283B54E88E6183CA
PROJ=$(cd "$(dirname "$0")/.." && pwd)
OUT=$PROJ/evidencias/medicoes/p03_tempo_subscritores.txt

imsi() { printf "%015d" $((10#$PRIMEIRO + $1)); }
ULTIMO=$(imsi $((N - 1)))
FILTRO="{imsi: {\$gte: \"$PRIMEIRO\", \$lte: \"$ULTIMO\"}}"
contar() { mongosh --quiet "$DB" --eval "db.subscribers.countDocuments($FILTRO)"; }

case $MET in
  contar) echo "$(contar) subscritores entre $PRIMEIRO e $ULTIMO"; exit ;;
  apagar) mongosh --quiet "$DB" --eval "print(db.subscribers.deleteMany($FILTRO).deletedCount + \" apagados\")"; exit ;;
  dbctl)  [[ -x $DBCTL ]] || { echo "Não encontro o $DBCTL (ver o wget no início deste script)"; exit 1; } ;;
  mongosh) ;;
  *) echo "método desconhecido: $MET"; exit 1 ;;
esac

JA=$(contar)
[[ $JA == 0 ]] || { echo "Já há $JA subscritores entre $PRIMEIRO e $ULTIMO: corre primeiro '$0 apagar $N $PRIMEIRO'"; exit 1; }

echo "A criar $N subscritores ($PRIMEIRO a $ULTIMO) com o método $MET..."
t0=$(date +%s%N)
if [[ $MET == dbctl ]]; then
  for ((i = 0; i < N; i++)); do
    "$DBCTL" add_ue_with_slice "$(imsi $i)" $K $OPC internet 1 010203 >/dev/null
  done
else
  mongosh --quiet "$DB" --eval "
    const gbps = {uplink: {value: 1, unit: 3}, downlink: {value: 1, unit: 3}};
    const docs = [];
    for (let i = 0; i < $N; i++) docs.push({
      imsi: (BigInt('$PRIMEIRO') + BigInt(i)).toString().padStart(15, '0'), schema_version: 1,
      security: {k: '$K', opc: '$OPC', amf: '8000', sqn: NumberLong('0')},
      ambr: gbps, subscriber_status: 0, operator_determined_barring: 0, network_access_mode: 0,
      subscribed_rau_tau_timer: 12, access_restriction_data: 32,
      slice: [{sst: 1, sd: '010203', default_indicator: true, session: [{
        name: 'internet', type: 3, ambr: gbps, pcc_rule: [],
        qos: {index: 9, arp: {priority_level: 8, pre_emption_capability: 1, pre_emption_vulnerability: 1}}
      }]}]
    });
    db.subscribers.insertMany(docs);"
fi
ms=$(( ($(date +%s%N) - t0) / 1000000 ))

FEITOS=$(contar)
[[ $FEITOS == "$N" ]] || { echo "Só ficaram $FEITOS de $N no MongoDB"; exit 1; }
mkdir -p "$(dirname "$OUT")"
LINHA="$(date '+%Y-%m-%d %H:%M:%S')  método=$MET  N=$N  $PRIMEIRO..$ULTIMO  tempo=$(printf '%d.%03d' $((ms / 1000)) $((ms % 1000))) s"
echo "$LINHA" | tee -a "$OUT"
