#!/usr/bin/env bash
# Free5GC na mesma VM, para medir o AMBR do ponto 4 nas mesmas condições do Open5GS (mesmo UERANSIM, tudo em loopback).
# Free5GC v4.3.0 compilado em ~/dl/free5gc, módulo gtp5g v0.10.2 (de ~/dl/gtp5g; a UPF v4.3.0 recusa o v0.10.3). Configuração em configs/free5gc/:
# a do Free5GC com PLMN 001/01, TAC 1 e slices 1/010203 e 2/112233 (pool 10.60.0.0/16 no slice 1 e 10.61.0.0/16 no 2).
# Os dois cores não correm ao mesmo tempo: "ligar" pára o Open5GS e "desligar" volta a arrancar o que estava ligado.
#   sudo ./scripts/free5gc.sh ligar
#   ./scripts/free5gc.sh subscritores          # UE11, UE12 e UE21 na base free5gc, pela API da webconsole (só precisa do MongoDB)
#   sudo CORE=free5gc ./scripts/ponto4_testes.sh
#   sudo ./scripts/free5gc.sh desligar
set -euo pipefail
ACAO=${1:?uso: $0 ligar|subscritores|desligar}
[[ $ACAO == subscritores || $EUID -eq 0 ]] || exec sudo "$0" "$@"

USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
F5=${F5:-$USER_HOME/dl/free5gc}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/free5gc
RUN=/run/free5gc                       # PIDs e a lista dos serviços do Open5GS que estavam ligados
LOG=/var/log/free5gc
NFS=(nrf upf amf smf udr pcf udm nssf ausf)   # ordem do run.sh do Free5GC: NRF primeiro, UPF antes do SMF
NAT=(POSTROUTING -s 10.60.0.0/15 ! -o upfgtp -j MASQUERADE)

para_nfs() { # todos os processos do Free5GC com esta configuração, também os que ficaram de uma tentativa anterior
  local p="^bin/[a-z]+ -c $CFG/"
  pkill -f "$p" || true
  for _ in $(seq 20); do pgrep -f "$p" >/dev/null || break; sleep 0.25; done
  pkill -9 -f "$p" || true   # a webconsole ignora o SIGTERM
  rm -f "$RUN"/*.pid
}

if [[ $ACAO == ligar ]]; then
  [[ -x $F5/bin/amf ]] || { echo "Falta compilar o Free5GC em $F5"; exit 1; }
  mkdir -p "$RUN" "$LOG"
  para_nfs   # se já estava ligado
  echo "== Parar o Open5GS"
  # Numa segunda chamada o Open5GS já está parado: manter a lista da primeira, senão o desligar não o voltava a arrancar
  [[ -e $RUN/open5gs_ligados ]] || systemctl list-units 'open5gs-*' --state=active --no-legend --plain | awk '{print $1}' >"$RUN/open5gs_ligados"
  systemctl stop $(cat "$RUN/open5gs_ligados") 2>/dev/null || true
  echo "   parados: $(wc -l <"$RUN/open5gs_ligados") serviços (voltam a arrancar com: $0 desligar)"

  echo "== gtp5g, NAT para 10.60.0.0/15"
  modprobe gtp5g
  iptables -t nat -C "${NAT[@]}" 2>/dev/null || iptables -t nat -I "${NAT[@]}"
  iptables -C FORWARD -j ACCEPT 2>/dev/null || iptables -I FORWARD -j ACCEPT

  echo "== Funções do Free5GC (logs em $LOG)"
  cd "$F5"   # os NFs procuram cert/ e o resto a partir daqui
  for nf in "${NFS[@]}"; do
    nohup "bin/$nf" -c "$CFG/${nf}cfg.yaml" >"$LOG/$nf.log" 2>&1 &
    echo $! >"$RUN/$nf.pid"
    sleep 1
  done
  for _ in $(seq 30); do ss -lnS | grep -q '127.0.0.18:38412' && break; sleep 0.5; done
  sleep 2
  for p in "$RUN"/*.pid; do
    n=$(basename "$p" .pid)
    if kill -0 "$(cat "$p")" 2>/dev/null; then printf "   %-10s a correr\n" "$n"
    else printf "   %-10s PAROU:\n" "$n"; tail -3 "$LOG/$n.log"; exit 1; fi
  done
  ss -lnS | grep -q '127.0.0.18:38412' && echo "   AMF à escuta em 127.0.0.18:38412 (NGAP)" || { echo "   AMF sem NGAP"; exit 1; }

elif [[ $ACAO == subscritores ]]; then
  # A webconsole só serve para criar os subscritores (ficam no MongoDB): arranca aqui e pára no fim
  ss -ltn | grep -q ':5000 ' && { echo "A porta 5000 está ocupada (webconsole antiga?): sudo $0 desligar"; exit 1; }
  (cd "$F5/webconsole" && exec bin/webconsole -c "$CFG/webuicfg.yaml" >/tmp/free5gc_webconsole.log 2>&1) &
  WEB=$!
  trap 'kill -9 $WEB 2>/dev/null' EXIT
  # Mesma K, OPc, slices e AMBR da tabela do guião; o UE-AMBR fica igual ao Session-AMBR, como no Open5GS
  python3 - <<'EOF'
import json, urllib.request
API = "http://127.0.0.1:5000/api"
def pede(metodo, caminho, corpo=None, token=None):
    r = urllib.request.Request(API + caminho, method=metodo, data=json.dumps(corpo).encode() if corpo is not None else None,
                               headers={"Content-Type": "application/json", **({"Token": token} if token else {})})
    with urllib.request.urlopen(r, timeout=10) as resp:
        t = resp.read()
        return json.loads(t) if t else None
import time
for tentativa in range(20):   # a webconsole demora uns segundos a criar o utilizador admin
    try:
        token = pede("POST", "/login", {"username": "admin", "password": "free5gc"})["access_token"]
        break
    except Exception:
        if tentativa == 19: raise
        time.sleep(1)
K, OPC = "465B5CE8B199B49FAA5F0A2EE238A6BC", "E8ED289DEBA952E4283B54E88E6183CA"
UES = {"001010000000011": ([(1, "010203")], 10, 20),
       "001010000000012": ([(1, "010203"), (2, "112233")], 100, 200),
       "001010000000021": ([(1, "010203")], 1, 2)}
for imsi, (slices, ul, dl) in UES.items():
    ambr = {"uplink": f"{ul} Mbps", "downlink": f"{dl} Mbps"}
    chave = lambda sst, sd: f"{sst:02x}{sd}"
    dnn = {"internet": {"sscModes": {"defaultSscMode": "SSC_MODE_1", "allowedSscModes": ["SSC_MODE_2", "SSC_MODE_3"]},
                        "pduSessionTypes": {"defaultSessionType": "IPV4", "allowedSessionTypes": ["IPV4"]},
                        "sessionAmbr": ambr, "5gQosProfile": {"5qi": 9, "arp": {"priorityLevel": 8}, "priorityLevel": 8}}}
    sub = {
        "plmnID": "00101", "ueId": f"imsi-{imsi}",
        "AuthenticationSubscription": {
            "authenticationManagementField": "8000", "authenticationMethod": "5G_AKA", "sequenceNumber": "000000000001",
            "milenage": {"op": {"encryptionAlgorithm": 0, "encryptionKey": 0, "opValue": ""}},
            "opc": {"encryptionAlgorithm": 0, "encryptionKey": 0, "opcValue": OPC},
            "permanentKey": {"encryptionAlgorithm": 0, "encryptionKey": 0, "permanentKeyValue": K}},
        "AccessAndMobilitySubscriptionData": {
            "gpsis": [f"msisdn-09000000{imsi[-2:]}"], "subscribedUeAmbr": ambr,   # a webconsole rebenta com a lista vazia
            "nssai": {"defaultSingleNssais": [{"sst": slices[0][0], "sd": slices[0][1], "isDefault": True}],
                      "singleNssais": [{"sst": s, "sd": d} for s, d in slices[1:]]}},
        "SessionManagementSubscriptionData": [{"singleNssai": {"sst": s, "sd": d}, "dnnConfigurations": dnn} for s, d in slices],
        "SmfSelectionSubscriptionData": {"subscribedSnssaiInfos": {chave(s, d): {"dnnInfos": [{"dnn": "internet"}]} for s, d in slices}},
        "AmPolicyData": {"subscCats": ["free5gc"]},
        "SmPolicyData": {"smPolicySnssaiData": {chave(s, d): {"snssai": {"sst": s, "sd": d},
                                                              "smPolicyDnnData": {"internet": {"dnn": "internet"}}} for s, d in slices}},
        "FlowRules": [], "QosFlows": [], "ChargingDatas": []}
    try: pede("DELETE", f"/subscriber/imsi-{imsi}/00101", token=token)
    except Exception: pass
    pede("POST", f"/subscriber/imsi-{imsi}/00101", sub, token)
    print(f"   imsi-{imsi}: slices {', '.join(f'{s}/{d}' for s, d in slices)}, AMBR {ul}/{dl} Mbps")
EOF

else
  echo "== Parar o Free5GC"
  para_nfs
  ip link delete upfgtp 2>/dev/null || true
  iptables -t nat -D "${NAT[@]}" 2>/dev/null || true
  iptables -D FORWARD -j ACCEPT 2>/dev/null || true
  modprobe -r gtp5g 2>/dev/null || true
  echo "== Voltar a arrancar o Open5GS"
  [[ -s $RUN/open5gs_ligados ]] && systemctl start $(cat "$RUN/open5gs_ligados")
  rm -f "$RUN/open5gs_ligados"
  sleep 3
  systemctl list-units 'open5gs-*' --no-legend --plain | awk '{printf "   %-28s %s\n", $1, $4}'
  echo "Feito. Arranca outra vez os gNBs e os UEs do Open5GS."
fi
