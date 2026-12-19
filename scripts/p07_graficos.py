#!/usr/bin/env python3
"""Ponto 7: gráficos a partir dos dados do ponto7_patamar.sh (sem precisar do Grafana).

    python3 scripts/p07_graficos.py evidencias/medicoes/p07_<data>

Lê janelas.csv e patamar_<N>/{processos.csv, docker.csv, api_nms.csv, t_pdu.txt}
e, se o Prometheus do NMS estiver acessível (localhost:9099), os UEs e sessões ao longo do teste.
Escreve os PNG em <pasta>/graficos/.
"""
import csv
import json
import sys
import urllib.parse
import urllib.request
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

# Cores categóricas em ordem fixa (paleta de referência validada); cada processo tem sempre a mesma cor.
CAT = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
PROCESSOS = [  # (rótulo, nomes de processo agrupados)
    ("AMF", {"open5gs-amfd"}),
    ("SMF", {"open5gs-smfd"}),
    ("UPF", {"open5gs-upfd"}),
    ("UERANSIM UEs", {"nr-ue"}),
    ("UERANSIM gNB", {"nr-gnb"}),
    ("MongoDB", {"mongod"}),
    ("Outras NFs", {"open5gs-ausfd", "open5gs-udmd", "open5gs-udrd", "open5gs-pcfd", "open5gs-nrfd",
                    "open5gs-nssfd", "open5gs-bsfd", "open5gs-seppd"}),
    ("SCP", {"open5gs-scpd"}),
]
COR = {rot: CAT[i] for i, (rot, _) in enumerate(PROCESSOS)}
# Patamares (magnitude): um só tom, do claro para o escuro
SEQ = ["#84b9f3", "#519ced", "#257de0", "#1b64be", "#0e3d7e"]
TXT, TXT2, GRELHA = "#191919", "#666666", "#e6e6e6"

plt.rcParams.update({
    "font.size": 10, "axes.edgecolor": GRELHA, "axes.labelcolor": TXT2, "xtick.color": TXT2, "ytick.color": TXT2,
    "axes.titlecolor": TXT, "axes.titlesize": 11, "axes.titleweight": "bold", "axes.grid": True, "grid.color": GRELHA,
    "grid.linewidth": 0.8, "axes.spines.top": False, "axes.spines.right": False, "legend.frameon": False,
    "lines.linewidth": 2, "savefig.dpi": 150, "savefig.bbox": "tight",
})


def rotulo(nome):
    for rot, nomes in PROCESSOS:
        if nome in nomes:
            return rot
    return None


def ler_csv(p):
    with open(p, newline="") as f:
        return list(csv.DictReader(f))


def mb(x):
    x = x.strip()
    v = float("".join(c for c in x if c.isdigit() or c == ".") or 0)
    return v * 1024 if "GiB" in x else v / 1024 if "KiB" in x else v


def prometheus(query, ini, fim):
    url = "http://localhost:9099/api/v1/query_range?" + urllib.parse.urlencode(
        {"query": query, "start": ini, "end": fim, "step": 5})
    try:
        with urllib.request.urlopen(url, timeout=5) as r:
            res = json.load(r)["data"]["result"]
        return [(float(t), float(v)) for t, v in res[0]["values"]] if res else []
    except Exception:
        return None


def guardar(fig, pasta, nome):
    fig.savefig(pasta / nome)
    plt.close(fig)
    print("  ", nome)


def main():
    run = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    jan = {int(r["N"]): {k: float(v) for k, v in r.items() if k != "N"} for r in ler_csv(run / "janelas.csv")}
    if not jan:
        sys.exit("janelas.csv vazio")
    ns = sorted(jan)
    # patamares espalhados pela rampa (claro = poucos UEs, escuro = muitos)
    cor_n = {n: SEQ[round(i * (len(SEQ) - 1) / max(len(ns) - 1, 1))] for i, n in enumerate(ns)}
    out = run / "graficos"
    out.mkdir(exist_ok=True)
    print("Gráficos em", out)

    # 1. Tempo até cada UE ter sessão PDU (curva acumulada por patamar)
    fig, ax = plt.subplots(figsize=(7, 4))
    for n in ns:
        f = run / f"patamar_{n}" / "t_pdu.txt"
        t = sorted(float(x) for x in f.read_text().split()) if f.exists() else []
        if t:
            ax.step(t, [100 * (i + 1) / n for i in range(len(t))], where="post", color=cor_n[n], label=f"{n} UEs")
            ax.annotate(f"{n} UEs: todos em {t[-1]:.1f} s", (t[-1], 100 * len(t) / n), xytext=(6, -4 - 13 * ns.index(n)),
                        textcoords="offset points", color=TXT, fontsize=9)
    ax.set(xlabel="segundos desde o arranque do nr-ue", ylabel="% dos UEs com sessão PDU",
           title="Tempo até cada UE ter sessão PDU", ylim=(0, 105))
    ax.set_xlim(left=0)
    ax.legend(loc="lower right")
    guardar(fig, out, "p07_registo.png")

    # 2. CPU e RAM por processo ao longo do teste (um painel por patamar, mesma escala)
    series = {}
    for n in ns:
        acc = defaultdict(lambda: defaultdict(lambda: [0.0, 0.0]))
        for r in ler_csv(run / f"patamar_{n}" / "processos.csv"):
            rot = rotulo(r["processo"])
            if rot:
                t = round(float(r["t"]) - jan[n]["t_ues"])
                acc[rot][t][0] += float(r["cpu_pct"])
                acc[rot][t][1] += float(r["rss_mb"])
        series[n] = acc
    for i, (campo, nome, ylab) in enumerate([(0, "cpu", "CPU (% de um core)"), (1, "ram", "RAM (MB)")]):
        fig, axs = plt.subplots(len(ns), 1, figsize=(8, 2.6 * len(ns)), sharex=True, sharey=True, squeeze=False)
        for ax, n in zip(axs[:, 0], ns):
            for rot, _ in PROCESSOS:
                pts = sorted(series[n].get(rot, {}).items())
                if pts:
                    ax.plot([p[0] for p in pts], [p[1][campo] for p in pts], color=COR[rot], label=rot)
            ax.axvline(0, color=TXT2, linewidth=1, linestyle="--")
            ax.axvline(jan[n]["t_todos"] - jan[n]["t_ues"], color=TXT2, linewidth=1, linestyle=":")
            ax.set_title(f"{n} UEs", loc="left")
            ax.set_ylabel(ylab)
        axs[-1, 0].set_xlabel("segundos desde o arranque do nr-ue (-- arranque, ··· todos com sessão)")
        axs[0, 0].legend(loc="upper left", bbox_to_anchor=(1.01, 1), title=None)
        fig.suptitle("CPU por processo" if nome == "cpu" else "RAM por processo", color=TXT, fontweight="bold")
        guardar(fig, out, f"p07_{nome}_tempo.png")

    # 3. Máximo de CPU e de RAM por processo em cada patamar (barras agrupadas)
    for campo, nome, ylab in [(0, "cpu", "CPU máxima (% de um core)"), (1, "ram", "RAM máxima (MB)")]:
        fig, ax = plt.subplots(figsize=(8, 4))
        rots = [rot for rot, _ in PROCESSOS if any(rot in series[n] for n in ns)]
        w = 0.8 / len(ns)
        for j, n in enumerate(ns):
            vals = [max((v[campo] for t, v in series[n].get(rot, {}).items() if t >= 0), default=0) for rot in rots]
            xs = [k + (j - (len(ns) - 1) / 2) * w for k in range(len(rots))]
            ax.bar(xs, vals, width=w * 0.9, color=cor_n[n], label=f"{n} UEs")
        ax.set_xticks(range(len(rots)), [r.replace(" ", "\n") for r in rots], fontsize=9)
        ax.set_axisbelow(True)
        ax.set(ylabel=ylab, title=f"{ylab.split(' (')[0]} por processo e patamar")
        ax.grid(axis="x", visible=False)
        ax.legend()
        guardar(fig, out, f"p07_{nome}_max.png")

    # 4. NMS: RAM dos containers (máximo durante a carga) e tempo de resposta da API da página RAN
    fig, ax = plt.subplots(figsize=(8, 4))
    conts = set()
    mem = {}
    for n in ns:
        m = defaultdict(float)
        for r in ler_csv(run / f"patamar_{n}" / "docker.csv"):
            if float(r["t"]) >= jan[n]["t_ues"]:
                m[r["container"]] = max(m[r["container"]], mb(r["mem"]))
        mem[n] = m
        conts |= set(m)
    conts = sorted(conts, key=lambda c: -max(mem[n].get(c, 0) for n in ns))
    w = 0.8 / len(ns)
    for j, n in enumerate(ns):
        xs = [k + (j - (len(ns) - 1) / 2) * w for k in range(len(conts))]
        ax.bar(xs, [mem[n].get(c, 0) for c in conts], width=w * 0.9, color=cor_n[n], label=f"{n} UEs")
    ax.set_xticks(range(len(conts)), [c.replace("open5gs-", "").replace("nms-", "nms\n") for c in conts], fontsize=9)
    ax.set(ylabel="RAM máxima (MB)", title="RAM dos containers do NMS")
    ax.set_axisbelow(True)
    ax.grid(axis="x", visible=False)
    ax.legend()
    guardar(fig, out, "p07_nms_ram.png")

    fig, ax = plt.subplots(figsize=(7, 3.5))
    for n in ns:
        pts = [(float(r["t"]) - jan[n]["t_ues"], float(r["segundos"]) * 1000)
               for r in ler_csv(run / f"patamar_{n}" / "api_nms.csv") if r["segundos"]]
        if pts:
            ax.plot([p[0] for p in pts], [p[1] for p in pts], color=cor_n[n], marker="o", markersize=4, label=f"{n} UEs")
    ax.axvline(0, color=TXT2, linewidth=1, linestyle="--")
    ax.set(xlabel="segundos desde o arranque do nr-ue", ylabel="ms",
           title="Tempo de resposta da API da página RAN (/api/interface-status)")
    ax.set_ylim(bottom=0)
    ax.legend()
    guardar(fig, out, "p07_nms_api.png")

    # 5. UEs e sessões vistos pelo Prometheus (o que o Grafana mostra), ao longo de todo o teste
    ini, fim = min(j["t_inicio"] for j in jan.values()) - 30, max(j["t_fim"] for j in jan.values()) + 30
    dados = {rot: prometheus(q, ini, fim) for rot, q in
             [("AMF ran_ue (UEs ligados)", "ran_ue"), ("SMF ues_active (UEs com sessão)", "ues_active")]}
    if not any(dados.values()):
        print("   (sem dados do Prometheus em localhost:9099 para estas horas: sem p07_prometheus_ues.png)")
    else:
        fig, ax = plt.subplots(figsize=(8, 3.5))
        for k, (rot, pts) in enumerate(dados.items()):
            if pts:
                ax.plot([(t - ini) / 60 for t, _ in pts], [v for _, v in pts], color=CAT[k], label=rot,
                        drawstyle="steps-post")
        for n in ns:
            ax.axvspan((jan[n]["t_ues"] - ini) / 60, (jan[n]["t_fim"] - ini) / 60, color="#f2f2f2", zorder=0)
            ax.annotate(f"{n} UEs", ((jan[n]["t_ues"] - ini) / 60, 0), xytext=(2, 4), textcoords="offset points",
                        color=TXT2, fontsize=9)
        ax.set(xlabel="minutos desde o início do teste", ylabel="UEs",
               title="UEs vistos pelo Prometheus (recolha de 15 em 15 s)")
        ax.set_ylim(bottom=0)
        ax.legend(loc="upper left")
        guardar(fig, out, "p07_prometheus_ues.png")


if __name__ == "__main__":
    main()
