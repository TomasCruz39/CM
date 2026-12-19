#!/usr/bin/env python3
"""Ponto 7, parte B: gráficos a partir dos dados do ponto7_iperf.sh.

    python3 scripts/p07_graficos_iperf.py evidencias/medicoes/p07_iperf_<data>

Lê niveis.csv e processos.csv e escreve os PNG em <pasta>/graficos/.
"""
import csv
import sys
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

# Mesmas cores e mesma ordem fixa da parte A (p07_graficos.py); o iperf3 fica no slot seguinte.
CAT = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
PROCESSOS = [
    ("AMF", {"open5gs-amfd"}),
    ("SMF", {"open5gs-smfd"}),
    ("UPF", {"open5gs-upfd"}),
    ("UERANSIM UEs", {"nr-ue"}),
    ("UERANSIM gNB", {"nr-gnb"}),
    ("MongoDB", {"mongod"}),
    ("iperf3", {"iperf3"}),
]
COR = {rot: CAT[i] for i, (rot, _) in enumerate(PROCESSOS)}
SEQ = ["#84b9f3", "#519ced", "#257de0", "#1b64be", "#0e3d7e"]
SENTIDO = {"uplink": ("Uplink (UE → PC)", CAT[0]), "downlink": ("Downlink (PC → UE)", CAT[1])}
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


def guardar(fig, pasta, nome):
    fig.savefig(pasta / nome)
    plt.close(fig)
    print("  ", nome)


def main():
    run = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    niveis = [dict(r, nivel=int(r["nivel"]), t_ini=float(r["t_ini"]), t_fim=float(r["t_fim"]),
                   total_mbps=float(r["total_mbps"] or 0)) for r in ler_csv(run / "niveis.csv")]
    ks = sorted({n["nivel"] for n in niveis})
    out = run / "graficos"
    out.mkdir(exist_ok=True)
    print("Gráficos em", out)

    # CPU por processo (somando os PIDs com o mesmo rótulo) em cada segundo
    cpu = defaultdict(lambda: defaultdict(float))
    for r in ler_csv(run / "processos.csv"):
        rot = rotulo(r["processo"])
        if rot:
            cpu[rot][round(float(r["t"]))] += float(r["cpu_pct"])

    def media(rot, a, b):  # média por segundo dentro da janela, sem os 2 primeiros segundos (arranque do TCP)
        v = [c for t, c in cpu[rot].items() if a + 2 <= t <= b]
        return sum(v) / len(v) if v else 0.0

    # 1. Débito total por número de UEs
    fig, ax = plt.subplots(figsize=(7, 4))
    w = 0.38
    for j, s in enumerate(["uplink", "downlink"]):
        nome, cor = SENTIDO[s]
        vals = [next((n["total_mbps"] for n in niveis if n["nivel"] == k and n["sentido"] == s), 0) for k in ks]
        xs = [i + (j - 0.5) * w for i in range(len(ks))]
        ax.bar(xs, vals, width=w * 0.92, color=cor, label=nome)
        for x, v in zip(xs, vals):
            ax.annotate(f"{v:.0f}", (x, v), xytext=(0, 3), textcoords="offset points", ha="center", fontsize=8, color=TXT)
    ax.set_xticks(range(len(ks)), [f"{k} UE" + ("s" if k > 1 else "") for k in ks])
    ax.set(ylabel="Mbit/s (soma de todos os UEs)", title="Débito total com vários UEs ao mesmo tempo (iperf3, TCP)")
    ax.set_axisbelow(True)
    ax.grid(axis="x", visible=False)
    ax.legend()
    guardar(fig, out, "p07b_debito.png")

    # 2. CPU média por processo em cada teste (uplink e downlink lado a lado)
    # só os processos que trabalham durante os testes (AMF, SMF e MongoDB ficam a ~0 %)
    rots = [rot for rot, _ in PROCESSOS
            if max((media(rot, n["t_ini"], n["t_fim"]) for n in niveis), default=0) > 2]
    fig, axs = plt.subplots(1, 2, figsize=(11, 4), sharey=True)
    cor_k = {k: SEQ[round(i * (len(SEQ) - 1) / max(len(ks) - 1, 1))] for i, k in enumerate(ks)}
    w = 0.8 / len(ks)
    for ax, s in zip(axs, ["uplink", "downlink"]):
        for j, k in enumerate(ks):
            n = next((n for n in niveis if n["nivel"] == k and n["sentido"] == s), None)
            vals = [media(rot, n["t_ini"], n["t_fim"]) if n else 0 for rot in rots]
            xs = [i + (j - (len(ks) - 1) / 2) * w for i in range(len(rots))]
            ax.bar(xs, vals, width=w * 0.9, color=cor_k[k], label=f"{k} UE" + ("s" if k > 1 else ""))
        ax.axhline(100, color=TXT2, linewidth=1, linestyle="--")
        ax.set_xticks(range(len(rots)), [r.replace("UERANSIM ", "") + ("\n(UERANSIM)" if "UERANSIM" in r else "") for r in rots], fontsize=9)
        ax.set_title(SENTIDO[s][0], loc="left")
        ax.set_axisbelow(True)
        ax.grid(axis="x", visible=False)
    axs[0].set_ylabel("CPU média (% de um core; -- = 1 core cheio)")
    axs[1].legend()
    fig.suptitle("CPU durante os testes de débito", color=TXT, fontweight="bold")
    guardar(fig, out, "p07b_cpu.png")

    # 3. CPU ao longo de todo o teste, com as janelas de cada nível
    t0 = min(n["t_ini"] for n in niveis) - 5
    fig, ax = plt.subplots(figsize=(11, 4))
    for rot in ["UPF", "UERANSIM gNB", "UERANSIM UEs", "iperf3"]:
        pts = sorted(cpu[rot].items())
        if pts:
            ax.plot([t - t0 for t, _ in pts], [c for _, c in pts], color=COR[rot], label=rot)
    for n in niveis:
        ax.axvspan(n["t_ini"] - t0, n["t_fim"] - t0, color="#f2f2f2", zorder=0)
        ax.annotate(f"{n['nivel']} {'↑' if n['sentido'] == 'uplink' else '↓'}", (n["t_ini"] - t0, 1),
                    xycoords=("data", "axes fraction"), xytext=(3, -12), textcoords="offset points",
                    color=TXT2, fontsize=8)
    ax.axhline(100, color=TXT2, linewidth=1, linestyle="--")
    ax.set(xlabel="segundos (faixas cinzentas = testes: nº de UEs e sentido)", ylabel="CPU (% de um core)",
           title="CPU ao longo dos testes de débito")
    ax.set_ylim(bottom=0)
    ax.legend(loc="upper left", bbox_to_anchor=(1.01, 1))
    guardar(fig, out, "p07b_cpu_tempo.png")


if __name__ == "__main__":
    main()
