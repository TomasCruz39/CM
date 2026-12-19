#!/usr/bin/env python3
"""Ponto 7: estatística entre corridas (média, desvio-padrão e IC 95 % pela t de Student), como o scripts/estatistica.py.

    python3 scripts/p07_estatistica.py evidencias/medicoes/p07_<data>     # pasta com corrida_1, corrida_2, ...

A amostra é a CORRIDA, não o UE: os N UEs de uma corrida registam-se ao mesmo tempo, na mesma máquina e no mesmo
minuto, por isso não são independentes. De cada corrida tira-se um valor por métrica (por exemplo a mediana dos
tempos de registo dos 100 UEs) e o IC calcula-se sobre esses valores, um por corrida.
Escreve <pasta>/estatistica.md.
"""
import csv
import math
import statistics as st
import sys
from pathlib import Path

# t(0,975; gl) da t de Student, para gl = 1..30 (tabela clássica; o mesmo que scipy.stats.t.ppf(0.975, gl)).
# Assim o script não precisa do scipy. Acima de 30 graus de liberdade usa-se 1,96 (normal).
T975 = [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.160, 2.145, 2.131,
        2.120, 2.110, 2.101, 2.093, 2.086, 2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042]


def t975(gl):
    return T975[gl - 1] if gl <= 30 else 1.96


def ic95(xs):
    """(n, média, desvio, meia-largura do IC 95 %)"""
    n = len(xs)
    m = st.mean(xs)
    if n < 2:
        return n, m, float("nan"), float("nan")
    s = st.stdev(xs)
    return n, m, s, t975(n - 1) * s / math.sqrt(n)


def ler_csv(p):
    with open(p, newline="") as f:
        return list(csv.DictReader(f))


def valores(p):
    return sorted(float(x) for x in Path(p).read_text().split()) if Path(p).exists() else []


def mb(x):
    v = float("".join(c for c in x if c.isdigit() or c == ".") or 0)
    return v * 1024 if "GiB" in x else v / 1024 if "KiB" in x else v


# (rótulo, função que recebe (pasta do patamar, janela) e devolve um número dessa corrida)
def metricas():
    def proc(nome, campo, agg):
        nomes = {nome, nome.removeprefix("open5gs-").removesuffix("d")}   # open5gs-amfd (Open5GS) ou amf (Free5GC)
        def f(d, j):
            if not (d / "processos.csv").exists():
                return float("nan")
            v = [float(r[campo]) for r in ler_csv(d / "processos.csv")
                 if r["processo"] in nomes and j["t_ues"] <= float(r["t"]) <= j["t_fim"]]
            return agg(v) if v else float("nan")
        return f

    def dock(nome, campo, agg):
        def f(d, j):
            if not (d / "docker.csv").exists():
                return float("nan")
            v = [(mb(r[campo]) if campo == "mem" else float(r[campo])) for r in ler_csv(d / "docker.csv")
                 if r["container"] == nome and j["t_ues"] <= float(r["t"]) <= j["t_fim"]]
            return agg(v) if v else float("nan")
        return f

    def api(d, j):
        if not (d / "api_nms.csv").exists():
            return float("nan")
        v = [float(r["segundos"]) * 1000 for r in ler_csv(d / "api_nms.csv")
             if r["segundos"] and j["t_ues"] <= float(r["t"]) <= j["t_fim"]]
        return st.mean(v) if v else float("nan")

    def contar(texto):
        return lambda d, j: (d / "ue.log").read_text(errors="ignore").count(texto)

    def tempos(ficheiro, agg):
        def f(d, j):
            v = valores(d / ficheiro)
            return agg(v) if v else float("nan")
        return f

    return [
        ("Registo: mediana dos UEs (s)", tempos("t_registo.txt", st.median)),
        ("Registo: último UE (s)", tempos("t_registo.txt", max)),
        ("UEs registados", tempos("t_registo.txt", len)),
        ("Sessão PDU: mediana dos UEs (s)", tempos("t_pdu.txt", st.median)),
        ("Sessão PDU: último UE (s)", tempos("t_pdu.txt", max)),
        ("UEs com sessão PDU", tempos("t_pdu.txt", len)),
        ("UEs com *cell selection failure*", contar("Cell selection failure")),
        ("UEs com ressincronização do SQN", contar("SQN out of range")),
        ("CPU máx. AMF (%)", proc("open5gs-amfd", "cpu_pct", max)),
        ("CPU máx. SCP (%)", proc("open5gs-scpd", "cpu_pct", max)),
        ("CPU máx. SMF (%)", proc("open5gs-smfd", "cpu_pct", max)),
        ("CPU máx. NRF (%)", proc("open5gs-nrfd", "cpu_pct", max)),
        ("CPU máx. UDR (%)", proc("open5gs-udrd", "cpu_pct", max)),
        ("CPU máx. AUSF (%)", proc("open5gs-ausfd", "cpu_pct", max)),
        ("CPU máx. UDM (%)", proc("open5gs-udmd", "cpu_pct", max)),
        ("CPU máx. UPF (%)", proc("open5gs-upfd", "cpu_pct", max)),
        ("CPU máx. MongoDB (%)", proc("mongod", "cpu_pct", max)),
        ("CPU máx. gNB UERANSIM (%)", proc("nr-gnb", "cpu_pct", max)),
        ("CPU máx. UEs UERANSIM (%)", proc("nr-ue", "cpu_pct", max)),
        ("RAM máx. AMF (MB)", proc("open5gs-amfd", "rss_mb", max)),
        ("RAM máx. SMF (MB)", proc("open5gs-smfd", "rss_mb", max)),
        ("RAM máx. SCP (MB)", proc("open5gs-scpd", "rss_mb", max)),
        ("RAM máx. UEs UERANSIM (MB)", proc("nr-ue", "rss_mb", max)),
        ("NMS backend: CPU média (%)", dock("open5gs-nms-backend", "cpu_pct", st.mean)),
        ("NMS backend: CPU máx. (%)", dock("open5gs-nms-backend", "cpu_pct", max)),
        ("NMS GenieACS: RAM (MB)", dock("genieacs", "mem", max)),
        ("API da página RAN: média (ms)", api),
    ]


def fmt(x, casas):
    return "-" if math.isnan(x) else f"{x:.{casas}f}"


def main():
    base = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    corridas = sorted(base.glob("corrida_*"), key=lambda p: int(p.name.split("_")[1]))
    if not corridas:
        sys.exit(f"Não há pastas corrida_* em {base}")
    ns = sorted({int(r["N"]) for c in corridas for r in ler_csv(c / "janelas.csv")})
    dados = {}   # (métrica, N) -> [valor por corrida]
    for c in corridas:
        jan = {int(r["N"]): {k: float(v) for k, v in r.items() if k != "N"} for r in ler_csv(c / "janelas.csv")}
        for n in ns:
            if n not in jan:
                continue
            d = c / f"patamar_{n}"
            for rot, f in metricas():
                v = f(d, jan[n])
                if not math.isnan(v):
                    dados.setdefault((rot, n), []).append(v)

    linhas = [
        "# Ponto 7: estatística entre corridas",
        "",
        f"Gerado por `scripts/p07_estatistica.py` a partir de {len(corridas)} corridas em `{base}`.",
        "IC 95 % = média ± t(0,975; n−1)·s/√n, com **uma amostra por corrida** (os UEs de uma corrida não são independentes).",
        "CPU em % de um core (100 % = um core cheio), medida no `/proc` a cada segundo; RAM = memória residente.",
        "",
        "| Métrica | " + " | ".join(f"{n} UEs: média ± IC 95 % (desvio)" for n in ns) + " | n |",
        "|---|" + "---|" * len(ns) + "---|",
    ]
    for rot, _ in metricas():
        casas = 3 if "(s)" in rot else 0 if "UEs " in rot and "(" not in rot else 1
        cels, nmax = [], 0
        for n in ns:
            xs = dados.get((rot, n), [])
            if not xs:
                cels.append("-")
                continue
            k, m, s, h = ic95(xs)
            nmax = max(nmax, k)
            cels.append(f"{fmt(m, casas)} ± {fmt(h, casas)} ({fmt(s, casas)})")
        linhas.append(f"| {rot} | " + " | ".join(cels) + f" | {nmax} |")
    linhas += ["", "## Valores de cada corrida", ""]
    linhas.append("| Métrica | N | " + " | ".join(c.name for c in corridas) + " |")
    linhas.append("|---|---|" + "---|" * len(corridas))
    for rot, _ in metricas():
        for n in ns:
            xs = dados.get((rot, n), [])
            if xs:
                linhas.append(f"| {rot} | {n} | " + " | ".join(f"{x:.3f}" for x in xs) + " |")
    (base / "estatistica.md").write_text("\n".join(linhas) + "\n")
    print("\n".join(linhas[:8 + len(metricas())]))
    print(f"\nGravado em {base / 'estatistica.md'}")


if __name__ == "__main__":
    main()
