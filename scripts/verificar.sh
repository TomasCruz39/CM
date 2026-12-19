#!/usr/bin/env bash
# Verifica o estado da rede base (ponto 1) e a coerência core/gNB/UE (ponto 2).
# Não altera nada, corre com sudo para verificar também o NAT:  sudo ./scripts/verificar.sh
#
# Ficheiros do UERANSIM verificados (podem ser alterados por variáveis de ambiente):
#   GNB_CFG e UE_CFG  (por omissão: os ficheiros com que o gNB e o UE estão mesmo a correr;
#                      se estiverem parados, os do ponto 1 com o core em 999/70 e os cm-* nos outros casos)

USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
NMS_DIR=${NMS_DIR:-$USER_HOME/open5gs-nms}
CFG=/etc/open5gs

pick() { [[ -f $UERANSIM/config/$1 ]] && echo "$UERANSIM/config/$1" || echo "$UERANSIM/config/$2"; }
em_uso() {  # ficheiro passado com -c ao processo $1
  local f; f=$(ps -o args= -C "$1" | sed -nE 's/.* -c +([^ ]+).*/\1/p' | head -n 1)
  [[ -n $f && $f != /* ]] && f=$UERANSIM/$f
  [[ -f $f ]] && echo "$f"
}
if grep -qE '^ +mcc: *999' $CFG/amf.yaml; then GD=open5gs-gnb.yaml; UD=ponto1-ue.yaml; else GD=cm-gnb.yaml; UD=cm-ue.yaml; fi
GNB_CFG=${GNB_CFG:-$(em_uso nr-gnb || pick $GD open5gs-gnb.yaml)}
UE_CFG=${UE_CFG:-$(em_uso nr-ue || pick $UD open5gs-ue.yaml)}

FALHAS=0
ok()    { printf "  \e[32m[OK]\e[0m    %s\n" "$*"; }
ko()    { printf "  \e[31m[FALHA]\e[0m %s\n" "$*"; FALHAS=$((FALHAS+1)); }
aviso() { printf "  \e[33m[AVISO]\e[0m %s\n" "$*"; }
titulo(){ printf "\n\e[1m== %s\e[0m\n" "$*"; }

titulo "Core (systemd)"
systemctl is-active --quiet mongod && ok "mongod ativo" || ko "mongod parado"
for nf in nrf scp amf smf upf ausf udm udr pcf nssf bsf; do
  systemctl is-active --quiet open5gs-${nf}d && ok "${nf} ativo" || ko "${nf} parado (sudo systemctl start open5gs-${nf}d)"
done
for nf in mme sgwc sgwu hss pcrf; do
  systemctl is-active --quiet open5gs-${nf}d && aviso "${nf} (4G) está a correr; não é preciso para 5G"
done

titulo "NMS (docker)"
for c in open5gs-nms-nginx open5gs-nms-backend open5gs-nms-frontend open5gs-prometheus open5gs-grafana; do
  docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "$c" && ok "$c a correr" || ko "$c não está a correr (cd $NMS_DIR && docker compose up -d)"
done
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://localhost:8888/)
[[ $code == 200 ]] && ok "interface web em http://localhost:8888" || ko "http://localhost:8888 devolveu '$code'"

titulo "Rede"
[[ $(sysctl -n net.ipv4.ip_forward) == 1 ]] && ok "IP forwarding ligado" || ko "IP forwarding desligado (sudo sysctl -w net.ipv4.ip_forward=1)"
ip -4 addr show ogstun 2>/dev/null | grep -q '10.45.0.1/' && ok "ogstun com 10.45.0.1/16" || ko "ogstun não existe ou sem 10.45.0.1 (a UPF está a correr?)"
NAT_ARGS=(-t nat -C POSTROUTING -s 10.45.0.0/16 ! -o ogstun -j MASQUERADE)
if [[ $EUID -eq 0 ]]; then
  iptables "${NAT_ARGS[@]}" 2>/dev/null && ok "regra NAT para 10.45.0.0/16" || ko "falta a regra NAT (sudo ./scripts/setup_ponto1.sh)"
elif sudo -n true 2>/dev/null; then
  sudo iptables "${NAT_ARGS[@]}" 2>/dev/null && ok "regra NAT para 10.45.0.0/16" || ko "falta a regra NAT (sudo ./scripts/setup_ponto1.sh)"
else
  aviso "NAT não verificado: corre 'sudo ./scripts/verificar.sh' para o verificar"
fi

titulo "UERANSIM"
[[ -x $UERANSIM/build/nr-gnb && -x $UERANSIM/build/nr-ue ]] && ok "compilado em $UERANSIM/build" || ko "UERANSIM não compilado (cd $UERANSIM && make)"
[[ -f /etc/iproute2/rt_tables ]] && ok "/etc/iproute2/rt_tables existe" || ko "falta /etc/iproute2/rt_tables: o UE dá 'TUN configuration failure' (sudo ./scripts/setup_ponto1.sh)"
pgrep -x nr-gnb >/dev/null && ok "nr-gnb a correr" || aviso "nr-gnb não está a correr"
pgrep -x nr-ue  >/dev/null && ok "nr-ue a correr"  || aviso "nr-ue não está a correr"
NS=$(ls /run/netns 2>/dev/null | grep '^ueransim-' | head -n 1)
SUDO=(); [[ $EUID -eq 0 ]] || SUDO=(sudo -n)
if [[ -n $NS ]]; then
  ok "UE ligado no namespace $NS"
  if [[ $EUID -eq 0 ]] || sudo -n true 2>/dev/null; then
    UE_IP=$("${SUDO[@]}" ip netns exec "$NS" ip -4 -br addr show uesimtun0 2>/dev/null | awk '{print $3}')
    [[ -n $UE_IP ]] && ok "uesimtun0 com $UE_IP" || ko "o namespace existe mas não tem uesimtun0"
    "${SUDO[@]}" ip netns exec "$NS" ping -c 3 -W 2 -q 8.8.8.8 >/dev/null 2>&1 && ok "ping 8.8.8.8 pelo UE" || ko "ping 8.8.8.8 pelo UE falhou (sudo ./scripts/setup_ponto1.sh)"
  else
    aviso "ping pelo UE não testado: corre 'sudo ./scripts/verificar.sh'"
  fi
elif ip link show uesimtun0 >/dev/null 2>&1; then
  ko "uesimtun0 existe fora de um namespace: o kernel descarta o tráfego do UE (usar useNamespace: true)"
else
  ko "o UE não está ligado (não há uesimtun0)"
fi

titulo "Coerência core / gNB / UE  ($(basename "$GNB_CFG"), $(basename "$UE_CFG"))"
python3 -I - "$CFG/amf.yaml" "$CFG/nrf.yaml" "$CFG/smf.yaml" "$GNB_CFG" "$UE_CFG" <<'PY' || FALHAS=$((FALHAS+1))
import sys, yaml, subprocess
amf_f, nrf_f, smf_f, gnb_f, ue_f = sys.argv[1:]
# BaseLoader: tudo como texto (senão "sd: 010203" é lido como número octal)
L = lambda f: yaml.load(open(f), Loader=yaml.BaseLoader)
amf, nrf, smf, gnb, ue = map(L, (amf_f, nrf_f, smf_f, gnb_f, ue_f))
bad = 0
def ok(m): print(f"  \033[32m[OK]\033[0m    {m}")
def ko(m):
    global bad; bad += 1; print(f"  \033[31m[FALHA]\033[0m {m}")
def plmn(p): return f"{int(p['mcc']):03d}/{p['mnc'].zfill(2)}"
def sd(v):
    if v is None: return None
    v = v.lower()
    return v[2:].zfill(6) if v.startswith('0x') else v.zfill(6)
def sl(s): return (int(s['sst']), sd(s.get('sd')))
def tacs_of(v):
    v = v if isinstance(v, list) else [v]
    out = set()
    for x in v:
        if '-' in x:
            a, b = x.split('-'); out.update(range(int(a), int(b) + 1))
        else:
            out.add(int(x))
    return out

a = amf['amf']
core_plmns = {plmn(p['plmn_id']) for p in a.get('plmn_support', [])}
guami = {plmn(g['plmn_id']) for g in a.get('guami', [])}
tai = {plmn(t['plmn_id']) for t in a.get('tai', [])}
tacs = set()
for t in a.get('tai', []):
    tacs |= tacs_of(t['tac'])
nrf_plmns = {plmn(s['plmn_id']) for s in (nrf.get('nrf', {}).get('serving') or []) if 'plmn_id' in s}
gnb_plmn = plmn(gnb)
ue_plmn = plmn(ue)

print(f"  PLMN  amf.plmn_support={sorted(core_plmns)} guami={sorted(guami)} tai={sorted(tai)} nrf={sorted(nrf_plmns) or '-'} gNB={gnb_plmn} UE={ue_plmn}")
todos = core_plmns | guami | tai | nrf_plmns | {gnb_plmn, ue_plmn}
ok("PLMN igual em todo o lado") if len(todos) == 1 else ko(f"PLMN incoerente: {sorted(todos)}")

print(f"  TAC   amf={sorted(tacs)} gNB={gnb['tac']}")
ok("TAC do gNB está na lista do AMF") if int(gnb['tac']) in tacs else ko("TAC do gNB fora da lista do AMF: vai dar NG Setup Failure")

core_sl = {sl(s) for p in a.get('plmn_support', []) for s in p.get('s_nssai', [])}
gnb_sl = {sl(s) for s in gnb.get('slices', [])}
fmt = lambda S: sorted(f"{x}/{y}" if y else str(x) for x, y in S)
print(f"  Slices AMF={fmt(core_sl)} gNB={fmt(gnb_sl)}")
ok("slices do gNB suportados pelo AMF") if gnb_sl <= core_sl else ko(f"o gNB anuncia slices que o AMF não tem: {fmt(gnb_sl - core_sl)}")
for s in ue.get('sessions', []):
    t = sl(s['slice'])
    ok(f"sessão do UE no slice {fmt({t})[0]} existe no gNB") if t in gnb_sl else ko(f"sessão do UE no slice {fmt({t})[0]} não existe no gNB")

imsi = ue['supi'].replace('imsi-', '')
mccmnc = gnb_plmn.replace('/', '')
ok(f"IMSI {imsi} começa pelo PLMN") if imsi.startswith(mccmnc) else ko(f"IMSI {imsi} não começa por {mccmnc}")
try:
    n = subprocess.run(['mongosh', '--quiet', 'open5gs', '--eval', f'db.subscribers.countDocuments({{imsi:"{imsi}"}})'],
                       capture_output=True, text=True, timeout=15).stdout.strip()
    ok(f"subscritor {imsi} existe no MongoDB") if n == '1' else ko(f"subscritor {imsi} não existe no MongoDB (criar no NMS)")
except Exception as e:
    print(f"  \033[33m[AVISO]\033[0m não consegui consultar o MongoDB: {e}")
sys.exit(1 if bad else 0)
PY

#só python é que ajuda, às vezes

titulo "Resultado"
if [[ $FALHAS -eq 0 ]]; then printf "  \e[32mTudo bem.\e[0m\n"; else printf "  \e[31m%d verificação(ões) falharam.\e[0m\n" "$FALHAS"; fi
exit $(( FALHAS > 0 ))
