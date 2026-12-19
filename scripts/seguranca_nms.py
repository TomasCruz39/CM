#!/usr/bin/env python3
"""Testes de segurança do NMS (ponto 11, área Security). Só no nosso próprio NMS.
  python3 scripts/seguranca_nms.py limite    quantas passwords erradas até bloquear (5 IPs de origem)
  python3 scripts/seguranca_nms.py duracao   quanto tempo dura o bloqueio (5 IPs, cerca de 17 min)
  python3 scripts/seguranca_nms.py direto    o limite aguenta-se sem passar pelo nginx (porta 3001)?
  python3 scripts/seguranca_nms.py viewer    o que consegue um utilizador que não é administrador
Os IPs de origem são 127.0.0.x, para não bloquear o login do browser (127.0.0.1).
O resultado fica em evidencias/medicoes/p11_security_<teste>_<data>.txt, sem passwords nem chaves."""
import getpass, http.client, json, math, os, statistics as st, sys, time
from datetime import datetime

UTILIZADOR_FALSO = "teste_limite"      # não existe no NMS
IMSI = "001010000000001"
LINHAS = []


def diz(*a):
    print(*a, flush=True)
    LINHAS.append(" ".join(map(str, a)))


def pedido(metodo, caminho, corpo=None, origem="127.0.0.1", porta=8888, extra=None):
    """Devolve (código HTTP, cabeçalhos, corpo)."""
    c = http.client.HTTPConnection("127.0.0.1", porta, timeout=15, source_address=(origem, 0))
    try:
        c.request(metodo, caminho, json.dumps(corpo) if corpo is not None else None,
                  {"Content-Type": "application/json", **(extra or {})})
        r = c.getresponse()
        return r.status, r.headers, r.read()
    finally:
        c.close()


def falha_login(origem, **k):
    return pedido("POST", "/api/auth/login", {"username": UTILIZADOR_FALSO, "password": "errada-de-proposito"}, origem, **k)[0]


def ate_bloquear(origem):
    """Falha o login até receber 429. Devolve (falhas aceites antes do bloqueio, hora da 1.ª, hora do bloqueio)."""
    t0 = time.time()
    for i in range(30):
        cod = falha_login(origem)
        if cod == 429:
            return i, t0, time.time()
        if cod != 401:
            sys.exit(f"resposta inesperada: HTTP {cod}")
    sys.exit("30 tentativas sem bloqueio")


def limite():
    ns = []
    for x in range(11, 16):
        n, t0, t1 = ate_bloquear(f"127.0.0.{x}")
        if n == 0:
            sys.exit(f"127.0.0.{x} ainda está bloqueado de um teste anterior: esperar 15 min")
        ns.append(n)
        diz(f"IP 127.0.0.{x}: {n} passwords erradas aceites (401), a {n + 1}.ª foi bloqueada (429) ao fim de {t1 - t0:.2f} s")
    diz(f"n = {len(ns)}   falhas até bloquear: mín = {min(ns)}   máx = {max(ns)}")
    diz("Cada IP começou a contar do zero: o limite é por IP, não por utilizador.")


def duracao():
    ini, fim, proxima = {}, {}, {}
    for x in range(21, 26):
        ip = f"127.0.0.{x}"
        n, t0, t1 = ate_bloquear(ip)
        if n == 0:
            sys.exit(f"{ip} ainda está bloqueado de um teste anterior: esperar 15 min")
        ini[ip] = (t0, t1)
        diz(f"{datetime.now():%H:%M:%S} {ip} bloqueado depois de {n} falhas")
        time.sleep(5)
    print("A tentar de 2 em 2 s até cada um desbloquear (cerca de 15 min)...", flush=True)
    while len(fim) < len(ini):
        for ip in ini:
            if ip not in fim and falha_login(ip) != 429:
                fim[ip] = time.time()
                diz(f"{datetime.now():%H:%M:%S} {ip} desbloqueado: {fim[ip] - ini[ip][0]:.1f} s depois da 1.ª falha")
        if time.time() - min(a for a, _ in ini.values()) > 1800:
            sys.exit("ao fim de 30 min ainda há IPs bloqueados")
        time.sleep(2)
    xs = [fim[ip] - ini[ip][0] for ip in ini]
    m, s = st.mean(xs), st.stdev(xs)
    diz(f"n = 5   média = {m:.1f} s   desvio = {s:.1f} s   IC 95 % = ± {2.776 * s / math.sqrt(5):.1f} s   (resolução: 2 s)")


def direto():
    for nome, porta in (("pelo nginx (8888)", 8888), ("direto ao backend (3001)", 3001)):
        cods = [falha_login("127.0.0.31", porta=porta, extra={"X-Forwarded-For": f"203.0.113.{i}"}) for i in range(1, 21)]
        diz(f"{nome}: 20 falhas com um IP inventado diferente em cada uma -> {cods.count(401)} aceites (401), {cods.count(429)} bloqueadas (429)")


def viewer():
    u = input("Utilizador viewer: ").strip()
    cod, h, corpo = pedido("POST", "/api/auth/login", {"username": u, "password": getpass.getpass("Password (não aparece): ")})
    if cod != 200:
        sys.exit(f"o login falhou: HTTP {cod}")
    cookie = {"Cookie": h["Set-Cookie"].split(";")[0]}
    papel = json.loads(corpo)["data"]["user"]["role"]
    if papel != "viewer":
        sys.exit(f"este utilizador é '{papel}': o teste é só para um viewer")
    diz("Sessão iniciada com o perfil: viewer")
    # Pedidos de escrita escolhidos para não mudarem nada, mesmo que passassem
    for nome, met, cam, c in (
        ("ler a configuração do AMF", "GET", "/api/config/amf", None),
        ("ver a lista de utilizadores do NMS", "GET", "/api/users", None),
        ("ver a ficha de um subscritor", "GET", f"/api/subscribers/{IMSI}", None),
        ("exportar todos os subscritores", "GET", "/api/subscribers/export", None),
        ("validar a configuração", "POST", "/api/config/validate", {}),
        ("criar um utilizador (pedido vazio)", "POST", "/api/users", {}),
        ("apagar um subscritor que não existe", "DELETE", "/api/subscribers/001019999999999", None)):
        cod, _, corpo = pedido(met, cam, c, extra=cookie)
        diz(f"{nome}: HTTP {cod} {'PERMITIDO' if cod < 300 else 'recusado' if cod == 403 else '(ver)'}")
        if cam.endswith(IMSI) and cod == 200:
            seg = json.loads(corpo).get("security") or {}
            for campo in ("k", "opc"):
                diz(f"   a ficha inclui {campo.upper()}: {'SIM, legível' if seg.get(campo) else 'não'}")
    pedido("POST", "/api/auth/logout", {}, extra=cookie)


TESTES = {f.__name__: f for f in (limite, duracao, direto, viewer)}
if len(sys.argv) != 2 or sys.argv[1] not in TESTES:
    sys.exit(__doc__)
teste = sys.argv[1]
agora = datetime.now()
diz(f"# {teste}, {agora:%d/%m/%Y %H:%M:%S}, open5gs-nms em http://127.0.0.1:8888")
TESTES[teste]()
pasta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "evidencias", "medicoes")
saida = os.path.join(pasta, f"p11_security_{teste}_{agora:%Y%m%d_%H%M%S}.txt")
with open(saida, "x") as f:
    f.write("\n".join(LINHAS) + "\n")
print("Guardado em evidencias/medicoes/" + os.path.basename(saida))
