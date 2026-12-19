#!/usr/bin/env python3
"""Tratamento estatístico das medições dos pontos 3 e 4: média, desvio-padrão e intervalo de confiança a 95 % (t de Student),
e teste de Welch para comparar o Open5GS com o Free5GC. Lê só ficheiros de evidencias/medicoes/ e escreve:
  evidencias/medicoes/estatistica_resumo.md   (tabelas)
  evidencias/graficos/*.png                   (gráficos para a apresentação)
Uso, na pasta do projeto: python3 scripts/estatistica.py
"""
import csv, glob, math, os, re, statistics as st
from datetime import datetime
from scipy import stats

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MED = os.path.join(PROJ, "evidencias", "medicoes")
GRAF = os.path.join(PROJ, "evidencias", "graficos")
AZUL, LARANJA, CINZA, TEXTO = "#2a78d6", "#eb6834", "#8a8984", "#52514e"


def ic95(xs):
    """(n, média, desvio, meia-largura do IC 95 %)"""
    n = len(xs)
    m = st.mean(xs)
    if n < 2:
        return n, m, 0.0, float("nan")
    s = st.stdev(xs)
    return n, m, s, stats.t.ppf(0.975, n - 1) * s / math.sqrt(n)


def fmt(xs, d=2):
    n, m, s, h = ic95(xs)
    return f"{m:.{d}f} | {s:.{d}f} | ± {h:.{d}f} | {n}"


def ultimo(padrao):
    fs = sorted(glob.glob(os.path.join(MED, padrao)))
    return fs[-1] if fs else None


def le_csv(f):
    linhas = []
    with open(f) as fh:
        for r in csv.DictReader(fh):
            if r["valor"]:
                r["valor"] = float(r["valor"])
                linhas.append(r)
    return linhas


def sel(linhas, teste, ue=None, ambr=None):
    return [r["valor"] for r in linhas if r["teste"] == teste and (ue is None or r["ue"] == ue)
            and (ambr is None or r["ambr_dl"] == str(ambr))]


out = ["# Estatística dos pontos 3 e 4", "",
       f"Gerado por `scripts/estatistica.py` em {datetime.now():%Y-%m-%d %H:%M}. "
       "IC 95 % = média ± t(0,975; n−1)·s/√n. Tudo a partir dos ficheiros em `evidencias/medicoes/`.", ""]

# ---------- Ponto 3: tempos de criar 100 subscritores ----------
nms = open(os.path.join(MED, "p03_tempo_nms_registos.txt")).read()
sim = [float(x) for x in re.findall(r"SIM Generator\s+\S+\s+([\d.]+) s", nms)]
imp = [float(x) for x in re.findall(r"Import CSV \(mesmos 100 do script\)\s+\S+\s+([\d.]+) s", nms)]
scr = open(os.path.join(MED, "p03_tempo_subscritores.txt")).read()
dbctl = [float(x) for x in re.findall(r"método=dbctl .*tempo=([\d.]+) s", scr)]
mong = [float(x) for x in re.findall(r"método=mongosh .*tempo=([\d.]+) s", scr)]
# WebUI: intervalo entre gravações seguidas (hora do ObjectId, resolução 1 s), dentro de cada volta de 5
web = open(os.path.join(MED, "p03_tempo_webui.txt")).read()
hora = {int(i[-3:]): datetime.strptime(h, "%H:%M:%S") for i, h in re.findall(r"(00101000000\d{4}) (\d\d:\d\d:\d\d)", web)}
voltas = [range(302, 306), range(306, 311), range(311, 316)]
interv = [(hora[b] - hora[a]).total_seconds() for v in voltas for a, b in zip(v, v[1:]) if a in hora and b in hora]
out += ["## Ponto 3: criar 100 subscritores", "",
        "| Método | Média (s) | Desvio (s) | IC 95 % (s) | n | Fonte |", "|---|---|---|---|---|---|",
        f"| `mongosh` (`insertMany`) | {fmt(mong, 3)} | script, ao ms |",
        f"| NMS, *Import CSV* | {fmt(imp, 3)} | registos do NMS, ao ms |",
        f"| NMS, *SIM Generator* | {fmt(sim, 3)} | registos do NMS, ao ms |",
        f"| `open5gs-dbctl` | {fmt(dbctl, 1)} | script, ao ms |"]
api_f = os.path.join(MED, "p03_tempo_webui_api.txt")
api = [float(x) for x in re.findall(r"WebUI N=100\s+real=([\d.]+) s", open(api_f).read())] if os.path.exists(api_f) else []
if api:
    out.append(f"| WebUI, pedido do SAVE por script (sem a pessoa) | {fmt(api, 3)} | `scripts/webui_100.py`, ao µs |")
n, m, s, h = ic95(interv)
out += [f"| WebUI à mão, **por subscritor** | {fmt(interv, 1)} | hora de gravação no MongoDB (1 s) |",
        "", f"WebUI para 100: {100 * m / 60:.1f} min (IC 95 %: {100 * (m - h) / 60:.1f} a {100 * (m + h) / 60:.1f} min), "
        "assumindo o mesmo ritmo nos 100.", ""]

# ---------- Ponto 4 ----------
fo, ff = ultimo("p04_estatistica_open5gs_*.csv"), ultimo("p04_estatistica_free5gc_*.csv")
dados = {"Open5GS": le_csv(fo) if fo else [], "Free5GC": le_csv(ff) if ff else []}
fontes = ", ".join(f"`{os.path.basename(f)}`" for f in (fo, ff) if f)
out += ["## Ponto 4: débito por UE (Mbps)", "", f"Fontes: {fontes or '(ainda não há)'}.", ""]
testes = [("tcp_ul", "TCP UL"), ("tcp_dl", "TCP DL"), ("udp_ul_gnb_upf", "UDP UL a 2×AMBR: gNB → UPF"),
          ("udp_dl_upf_gnb", "UDP DL a 2×AMBR: **UPF → gNB**"), ("udp_dl_gnb_ue", "UDP DL a 2×AMBR: gNB → UE"),
          ("udp_dl_recebido", "UDP DL a 2×AMBR: recebido")]
AMBR = {"ue11": "10/20", "ue12": "100/200", "ue21": "1/2"}
for core, linhas in dados.items():
    if not linhas:
        continue
    out += [f"### {core}", "", "| UE (AMBR UL/DL) | Teste | Média | Desvio | IC 95 % | n |", "|---|---|---|---|---|---|"]
    for ue in ("ue11", "ue12", "ue21"):
        for t, nome in testes:
            xs = sel(linhas, t, ue)
            if xs:
                out.append(f"| {ue.upper()} ({AMBR[ue]}) | {nome} | {fmt(xs)} |")
    out.append("")

if dados["Open5GS"] and dados["Free5GC"]:
    out += ["### Open5GS vs Free5GC (teste t de Welch)", "",
            "| UE | Teste | Open5GS | Free5GC | Diferença | p | Significativa (α = 0,05)? |", "|---|---|---|---|---|---|---|"]
    for ue in ("ue11", "ue12", "ue21"):
        for t, nome in testes[:2]:
            a, b = sel(dados["Open5GS"], t, ue), sel(dados["Free5GC"], t, ue)
            if len(a) > 1 and len(b) > 1:
                p = stats.ttest_ind(a, b, equal_var=False).pvalue
                out.append(f"| {ue.upper()} | {nome} | {st.mean(a):.2f} | {st.mean(b):.2f} | {st.mean(a) - st.mean(b):+.2f} | "
                           f"{p:.3f} | {'sim' if p < 0.05 else 'não'} |")
    out.append("")

out += ["## Ponto 4: latência (RTT do ping, ms)", "", "| Core | Caminho | Média | Desvio | IC 95 % | n |", "|---|---|---|---|---|---|"]
CAM = [("rtt_mesmo_gnb", "UE11 → UE12 (mesmo gNB)"), ("rtt_gnbs_diferentes", "UE12 → UE21 (gNBs diferentes)"), ("rtt_internet", "UE11 → 8.8.8.8")]
for core, linhas in dados.items():
    for t, nome in CAM:
        xs = sel(linhas, t)
        if xs:
            out.append(f"| {core} | {nome} | {fmt(xs, 3)} |")
out.append("")

varr = [r for r in dados["Open5GS"] if r["teste"].startswith("varr_")]
if varr:
    vals = sorted({int(r["ambr_dl"]) for r in varr})
    out += ["## Ponto 4: varrimento do AMBR do UE11 (Open5GS, UL = DL, Mbps)", "",
            "| AMBR | TCP DL | UDP DL: UPF → gNB | UDP DL: recebido | UPF → gNB ÷ AMBR |", "|---|---|---|---|---|"]
    for v in vals:
        c = lambda t: ic95(sel(varr, t, ambr=v))
        tcp, upf, rec = c("varr_tcp_dl"), c("varr_udp_dl_upf_gnb"), c("varr_udp_dl_recebido")
        out.append(f"| {v} | {tcp[1]:.2f} ± {tcp[3]:.2f} | {upf[1]:.2f} ± {upf[3]:.2f} | {rec[1]:.2f} ± {rec[3]:.2f} | {upf[1] / v:.2f} |")
    out += ["", "(média ± meia-largura do IC 95 %; oferecido em UDP = 2 × AMBR)", ""]

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    os.makedirs(GRAF, exist_ok=True)
    fig, ax = plt.subplots(figsize=(7.5, 4.6), dpi=150)
    fig.patch.set_facecolor("#fcfcfb"); ax.set_facecolor("#fcfcfb")
    xs = vals
    for t, cor, nome in (("varr_udp_dl_upf_gnb", LARANJA, "UPF → gNB (o que a UPF deixa passar)"),
                         ("varr_udp_dl_recebido", AZUL, "recebido pelo UE (depois do gNB)")):
        r = [ic95(sel(varr, t, ambr=v)) for v in xs]
        ax.errorbar(xs, [q[1] for q in r], yerr=[q[3] for q in r], color=cor, lw=2, marker="o", ms=6, capsize=3, label=nome)
    ax.plot(xs, [2 * v for v in xs], color=CINZA, lw=1, ls="--", label="oferecido (2 × AMBR)")
    ax.plot(xs, xs, color=CINZA, lw=1, ls=":", label="AMBR configurado")
    ax.set_xscale("log"); ax.set_yscale("log")
    ax.set_xticks(xs); ax.set_xticklabels([str(v) for v in xs])
    ax.set_xlabel("AMBR do UE11 (Mbps, UL = DL)", color=TEXTO); ax.set_ylabel("Débito UDP no downlink (Mbps)", color=TEXTO)
    ax.set_title("Open5GS: a UPF deixa passar tudo; é o gNB que aplica o AMBR", color="#0b0b0b", fontsize=11)
    ax.grid(True, which="major", color="#e4e3df", lw=0.6); ax.tick_params(colors=TEXTO)
    for sp in ("top", "right"): ax.spines[sp].set_visible(False)
    ax.legend(frameon=False, fontsize=8, loc="upper left")
    fig.tight_layout(); fig.savefig(os.path.join(GRAF, "p04_varrimento_ambr.png")); plt.close(fig)
    out += ["![Varrimento do AMBR](../graficos/p04_varrimento_ambr.png)", ""]

if any(sel(l, t) for l in dados.values() for t, _ in CAM):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    os.makedirs(GRAF, exist_ok=True)
    fig, ax = plt.subplots(figsize=(7.5, 3.6), dpi=150)
    fig.patch.set_facecolor("#fcfcfb"); ax.set_facecolor("#fcfcfb")
    larg = 0.36
    for k, (core, cor) in enumerate((("Open5GS", AZUL), ("Free5GC", LARANJA))):
        r = [ic95(sel(dados[core], t)) if sel(dados[core], t) else (0, 0, 0, 0) for t, _ in CAM[:2]]
        pos = [i + (k - 0.5) * larg for i in range(2)]
        ax.bar(pos, [q[1] for q in r], larg * 0.92, yerr=[q[3] for q in r], color=cor, capsize=3, label=core)
        for p_, q in zip(pos, r):
            if q[0]: ax.text(p_, q[1] + q[3] + 0.05, f"{q[1]:.2f}", ha="center", fontsize=8, color=TEXTO)
    ax.set_xticks(range(2)); ax.set_xticklabels([n for _, n in CAM[:2]], color=TEXTO)
    ax.set_ylabel("RTT médio (ms), IC 95 %", color=TEXTO)
    ax.set_title("Latência entre UEs (sempre pela UPF)", color="#0b0b0b", fontsize=11)
    ax.grid(True, axis="y", color="#e4e3df", lw=0.6); ax.set_axisbelow(True); ax.tick_params(colors=TEXTO)
    for sp in ("top", "right"): ax.spines[sp].set_visible(False)
    ax.legend(frameon=False, fontsize=8)
    fig.tight_layout(); fig.savefig(os.path.join(GRAF, "p04_latencia.png")); plt.close(fig)
    out += ["![Latência](../graficos/p04_latencia.png)", ""]

open(os.path.join(MED, "estatistica_resumo.md"), "w").write("\n".join(out) + "\n")
print("\n".join(out))
