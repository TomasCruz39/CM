#!/usr/bin/env python3
"""Ponto 7, tipos de tráfego: estatística entre corridas (média, desvio-padrão e IC 95 % pela t de Student).

    python3 scripts/p07_trafego_estatistica.py evidencias/medicoes/p07_trafego_<data>

Tal como no p07_estatistica.py, a amostra é a CORRIDA: de cada corrida tira-se um valor por teste (o total dos
clientes iperf3, a mediana do ping) e o IC calcula-se sobre esses valores, um por corrida.

Os números são recalculados a partir dos JSON do iperf3 (não do testes.csv), porque acima de ~800 Mbit/s alguns
clientes UDP terminam com "error" (o canal de controlo TCP do iperf3 não passa na rede saturada). O testes.csv
contava esses clientes como válidos; aqui são excluídos e contados à parte, na coluna "falhados".
Escreve <pasta>/estatistica.md.
"""
import json
import math
import re
import statistics as st
import sys
from pathlib import Path

T975 = [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.160, 2.145, 2.131,
        2.120, 2.110, 2.101, 2.093, 2.086, 2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042]


def ic95(xs):
    xs = [x for x in xs if x is not None and not math.isnan(x)]
    n = len(xs)
    if n == 0:
        return "-"
    m = st.mean(xs)
    if n < 2:
        return f"{m:.4g} (n=1)"
    s = st.stdev(xs)
    h = (T975[n - 2] if n - 1 <= 30 else 1.96) * s / math.sqrt(n)
    return f"{m:.4g} ± {h:.2g}"


def iperf(pasta, prefixo):
    """Soma dos clientes válidos: enviado, recebido (Mbit/s), perda %, jitter médio, nº válidos, nº falhados."""
    env = rec = 0.0
    perdidos = pacotes = ok = falhados = 0
    jit = []
    for f in sorted(pasta.glob(f"{prefixo}_*.json")):
        try:
            d = json.loads(f.read_text())
        except Exception:
            falhados += 1
            continue
        e = d.get("end", {})
        if d.get("error") or not e:
            falhados += 1
            continue
        ok += 1
        env += (e.get("sum_sent") or e.get("sum") or {}).get("bits_per_second", 0)
        rec += (e.get("sum_received") or {}).get("bits_per_second", 0)
        s = e.get("sum", {})
        if "lost_packets" in s:
            perdidos += s["lost_packets"]
            pacotes += s["packets"]
            jit.append(s.get("jitter_ms", 0))
    nan = float("nan")
    return dict(enviado=env / 1e6 if ok else nan, recebido=rec / 1e6 if ok else nan,
                perda=100 * perdidos / pacotes if pacotes else nan,
                jitter=st.mean(jit) if jit else nan, ok=ok, falhados=falhados)


def ping(ficheiro):
    if not ficheiro.exists():
        return dict(mediana=float("nan"), p95=float("nan"), perda=float("nan"))
    txt = ficheiro.read_text()
    t = sorted(float(x) for x in re.findall(r"time=([\d.]+)", txt))
    m = re.search(r"(\d+) packets transmitted, (\d+) received", txt)
    perda = 100 * (1 - int(m.group(2)) / int(m.group(1))) if m and int(m.group(1)) else float("nan")
    if not t:
        return dict(mediana=float("nan"), p95=float("nan"), perda=perda)
    return dict(mediana=st.median(t), p95=t[min(len(t) - 1, int(0.95 * len(t)))], perda=perda)


def main():
    base = Path(sys.argv[1])
    corridas = sorted(base.glob("corrida_*"), key=lambda p: int(p.name.split("_")[1]))
    # nomes dos testes a partir dos ficheiros de ping: ping_<tipo>_<ues>_<taxa>_<sentido>.txt
    def chave(nome):
        tipo, ues, taxa, sentido = nome.split("_")
        return ({"repouso": 0, "tcp": 1, "udp": 2}[tipo], sentido, int(ues), int(taxa))
    testes = sorted({p.stem[5:] for c in corridas for p in c.glob("ping_*.txt")}, key=chave)

    linhas, detalhe = [], []
    for t in testes:
        tipo, ues, taxa, sentido = t.split("_")
        por = {"enviado": [], "recebido": [], "perda": [], "jitter": [], "ping": [], "p95": [], "pperda": []}
        falh = tot = 0
        for c in corridas:
            p = ping(c / f"ping_{t}.txt")
            por["ping"].append(p["mediana"]); por["p95"].append(p["p95"]); por["pperda"].append(p["perda"])
            if tipo == "repouso":
                continue
            r = iperf(c / "json", t)
            falh += r["falhados"]; tot += r["ok"] + r["falhados"]
            for k in ("enviado", "recebido", "perda", "jitter"):
                por[k].append(r[k])
            detalhe.append(f"| {c.name} | {t} | {r['enviado']:.0f} | {r['recebido']:.0f} | {r['perda']:.3f} | "
                           f"{r['ok']} | {r['falhados']} | {p['mediana']:.2f} |")
        taxa_txt = "-" if taxa == "0" else taxa
        linhas.append(f"| {tipo} | {sentido} | {ues} | {taxa_txt} | {ic95(por['enviado'])} | {ic95(por['recebido'])} | "
                      f"{ic95(por['perda']) if tipo == 'udp' else '-'} | {ic95(por['jitter']) if tipo == 'udp' else '-'} | "
                      f"{falh}/{tot} | {ic95(por['ping'])} | {ic95(por['p95'])} | {ic95(por['pperda'])} |")

    out = [f"# Ponto 7: tipos de tráfego, {len(corridas)} corridas ({base.name})", "",
           "Valores: média ± meia-largura do IC 95 % (t de Student, n = nº de corridas). Débitos em Mbit/s, "
           "somados pelos clientes iperf3 válidos; ping em ms (mediana e percentil 95 de cada corrida).", "",
           "**falhados**: clientes iperf3 que terminaram com erro, em todas as corridas. Nesses testes o total "
           "enviado/recebido só soma os clientes válidos e fica abaixo da taxa pedida.", "",
           "| tipo | sentido | UEs | taxa pedida | enviado | recebido | perda UDP % | jitter ms | falhados | "
           "ping mediana | ping p95 | ping perdidos % |",
           "|---|---|---|---|---|---|---|---|---|---|---|---|", *linhas, "",
           "## Valores por corrida", "",
           "| corrida | teste | enviado | recebido | perda % | válidos | falhados | ping mediana |",
           "|---|---|---|---|---|---|---|---|", *detalhe, ""]
    (base / "estatistica.md").write_text("\n".join(out))
    print("\n".join(out[:len(linhas) + 9]))
    print(f"\nGravado em {base / 'estatistica.md'}")


if __name__ == "__main__":
    main()
