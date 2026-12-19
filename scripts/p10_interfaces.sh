#!/usr/bin/env bash
# Ponto 10: arranca a WebUI do Open5GS (porta 9999) e a WebConsole do Free5GC (porta 5000) ao lado do NMS (porta 8888),
# para as comparar com o Open5GS a correr. Não precisa de sudo. Ctrl+C pára as duas.
#
#   ./scripts/p10_interfaces.sh
#
# Instalação (em ~/dl, fora do repositório; ver docs/guiao_ponto10.md):
#   WebUI:      Open5GS v2.8.0, webui/ (npm clean-install && npm run build), Node 20 em ~/dl/node
#   WebConsole: Free5GC v4.3.0, make webconsole (backend em Go + frontend React)
# Contas: a WebUI usa a conta "admin" criada pelo docs/assets/webui/mongo-init.js do Open5GS (só se ainda não houver contas);
#         a WebConsole cria a sua conta "admin" ao arrancar. As passwords por omissão estão na documentação de cada uma.
set -uo pipefail
DL=${DL:-$HOME/dl}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
export PATH=$DL/node/bin:$PATH

[[ -f $DL/open5gs/webui/server/index.js && -x $DL/free5gc/webconsole/bin/webconsole ]] ||
  { echo "Falta a WebUI em $DL/open5gs/webui ou a WebConsole em $DL/free5gc/webconsole"; exit 1; }
for p in 9999 5000; do ss -ltn | grep -q ":$p " && { echo "A porta $p já está ocupada"; exit 1; }; done

[[ $(mongosh --quiet open5gs --eval 'db.accounts.countDocuments()') == 0 ]] &&
  { echo "== Conta admin da WebUI (mongo-init.js do Open5GS)"; mongosh --quiet "$DL/open5gs/docs/assets/webui/mongo-init.js"; }

(cd "$DL/open5gs/webui" && HOSTNAME=127.0.0.1 PORT=9999 NODE_ENV=production exec node server/index.js) &
WEBUI=$!
(cd "$DL/free5gc/webconsole" && exec bin/webconsole -c "$PROJ/configs/free5gc/webuicfg.yaml") >/tmp/p10_webconsole.log 2>&1 &
WEBC=$!
trap 'kill $WEBUI 2>/dev/null; kill -9 $WEBC 2>/dev/null' EXIT INT TERM
sleep 3
echo
echo "WebUI do Open5GS:       http://localhost:9999"
echo "WebConsole do Free5GC:  http://localhost:5000   (log em /tmp/p10_webconsole.log)"
echo "open5gs-nms:            http://localhost:8888"
echo "Ctrl+C para parar a WebUI e a WebConsole."
wait
