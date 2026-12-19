#!/usr/bin/env python3
"""Cria 100 subscritores pela WebUI do Open5GS, pelo mesmo pedido que o botão SAVE do formulário envia
(POST /api/db/Subscriber, com o token CSRF e o JWT da sessão), um a seguir ao outro, e mede:
  - o tempo real do 1.º ao último pedido (time.perf_counter);
  - o CPU do servidor da WebUI (user e sys do processo node, de /proc/<pid>/stat).
Não inclui o tempo de uma pessoa a preencher o formulário: mede a WebUI sem o humano.
Uso (na VM, com a WebUI ligada e a série apagada):
  WEBUI_PASS=<password> python3 scripts/webui_100.py <pid do node> [primeiro IMSI] [N]
"""
import http.cookiejar, json, os, sys, time, urllib.request

BASE = "http://127.0.0.1:9999/api"
PID, PRIMEIRO, N = int(sys.argv[1]), int(sys.argv[2]) if len(sys.argv) > 2 else 1010000000101, int(sys.argv[3]) if len(sys.argv) > 3 else 100
TICK = os.sysconf("SC_CLK_TCK")
abre = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))


def pede(metodo, caminho, corpo=None, cab=None):
    r = urllib.request.Request(BASE + caminho, method=metodo, data=json.dumps(corpo).encode() if corpo is not None else None,
                               headers={"Content-Type": "application/json", **(cab or {})})
    with abre.open(r, timeout=10) as resp:
        t = resp.read()
        return json.loads(t) if t and resp.headers.get_content_type() == "application/json" else None


def cpu():  # (user, sys) em segundos do processo node
    campos = open(f"/proc/{PID}/stat").read().rsplit(")", 1)[1].split()
    return int(campos[11]) / TICK, int(campos[12]) / TICK


csrf = pede("GET", "/auth/csrf")["csrfToken"]
pede("POST", "/auth/login", {"username": "admin", "password": os.environ["WEBUI_PASS"]}, {"X-CSRF-TOKEN": csrf})
sessao = pede("GET", "/auth/session")
cab = {"X-CSRF-TOKEN": sessao["csrfToken"], "Authorization": "Bearer " + sessao["authToken"]}
gbps = {"uplink": {"value": 1, "unit": 3}, "downlink": {"value": 1, "unit": 3}}

u0, s0 = cpu()
t0 = time.perf_counter()
for i in range(N):
    pede("POST", "/db/Subscriber", {
        "imsi": f"{PRIMEIRO + i:015d}",
        "security": {"k": "465B5CE8B199B49FAA5F0A2EE238A6BC", "amf": "8000", "op": None, "opc": "E8ED289DEBA952E4283B54E88E6183CA"},
        "ambr": gbps,
        "slice": [{"sst": 1, "sd": "010203", "default_indicator": True, "session": [{
            "name": "internet", "type": 3, "ambr": gbps,
            "qos": {"index": 9, "arp": {"priority_level": 8, "pre_emption_capability": 1, "pre_emption_vulnerability": 1}}}]}]}, cab)
t1 = time.perf_counter()
u1, s1 = cpu()
print(f"WebUI N={N}  real={t1 - t0:.3f} s  servidor: user={u1 - u0:.2f} s sys={s1 - s0:.2f} s  ({(t1 - t0) / N * 1000:.1f} ms por subscritor)")
