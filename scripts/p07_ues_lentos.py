#!/usr/bin/env python3
"""Ponto 7: de onde vem o tempo dos UEs lentos (~2,6 s)? Simulador ou core?

    python3 scripts/p07_ues_lentos.py evidencias/medicoes/p07_<data>      # pasta com corrida_1, corrida_2, ...

Lê o ue.log de cada patamar (UERANSIM, nível debug) e, para cada UE, separa o tempo em duas partes:
  - espera no simulador: de "Cell selection failure" até "Sending Initial Registration" (o UE ainda não falou com o core);
  - tempo no core: de "Sending Initial Registration" até "Registration accept received".
Um UE é "lento" se demorou mais de 1,5 s desde a primeira linha do seu log até ao Registration accept.
"""
import re
import statistics as st
import sys
from collections import defaultdict
from datetime import datetime
from pathlib import Path

LINHA = re.compile(r"^\[([\d\- :.]+)\] \[(\d+)\|\w+\] \[\w+\] (.*)")
LENTO = 1.5  # s


def eventos(ue_log):
    ev = defaultdict(dict)
    for linha in open(ue_log, errors="ignore"):
        m = LINHA.match(linha)
        if not m:
            continue
        t = datetime.strptime(m[1], "%Y-%m-%d %H:%M:%S.%f").timestamp()
        ue, msg = m[2], m[3]
        ev[ue].setdefault("inicio", t)
        if "Cell selection failure" in msg:
            ev[ue].setdefault("falha", t)
        elif "Sending Initial Registration" in msg:
            ev[ue].setdefault("pedido", t)
        elif "Registration accept received" in msg:
            ev[ue].setdefault("aceite", t)
    return ev


def ms(xs):
    return f"{st.median(xs) * 1000:.0f} ms (máx. {max(xs) * 1000:.0f})" if xs else "-"


def main():
    base = Path(sys.argv[1])
    patamares = sorted({int(p.name.split("_")[1]) for p in base.glob("corrida_*/patamar_*")})
    print("| UEs | com falha | espera no simulador | tempo no core (com falha) | sem falha | tempo no core (sem falha) "
          "| lentos com falha | lentos sem falha |")
    print("|---|---|---|---|---|---|---|---|")
    for n in patamares:
        espera, core_f, core_ok = [], [], []
        lentos_f = lentos_ok = 0
        for log in sorted(base.glob(f"corrida_*/patamar_{n}/ue.log")):
            for e in eventos(log).values():
                if "pedido" not in e or "aceite" not in e:
                    continue
                lento = e["aceite"] - e["inicio"] > LENTO
                if "falha" in e:
                    espera.append(e["pedido"] - e["falha"])
                    core_f.append(e["aceite"] - e["pedido"])
                    lentos_f += lento
                else:
                    core_ok.append(e["aceite"] - e["pedido"])
                    lentos_ok += lento
        esp = f"{st.median(espera):.3f} s ({min(espera):.3f}–{max(espera):.3f})" if espera else "-"
        print(f"| {n} | {len(espera)} | {esp} | {ms(core_f)} | {len(core_ok)} | {ms(core_ok)} | {lentos_f} | {lentos_ok} |")


if __name__ == "__main__":
    main()
