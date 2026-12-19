#!/usr/bin/env python3
"""Média, desvio-padrão e IC 95 % (t de Student) dos cortes medidos pelo medir_corte.sh.
Com vários ficheiros, compara-os dois a dois com o teste t de Welch.
Uso: python3 scripts/estatistica_p02.py [-n 10] evidencias/medicoes/p02_corte_A_nms.txt [outros ficheiros...]"""
import argparse, itertools, math, os, re, statistics as st


def cauda(t, gl, passos=4000):
    """P(T > t), integrando a densidade da t de Student (Simpson, com t = raiz(gl)*tan(u))."""
    a, b = math.atan(t / math.sqrt(gl)), math.pi / 2
    c = math.exp(math.lgamma((gl + 1) / 2) - math.lgamma(gl / 2)) / math.sqrt(math.pi)
    f = lambda u: max(math.cos(u), 0.0) ** (gl - 1)
    h = (b - a) / passos
    return c * h / 3 * (f(a) + f(b) + sum((4 if i % 2 else 2) * f(a + i * h) for i in range(1, passos)))


def t975(gl):
    """Valor de t com 2,5 % de cada lado (bissecção)."""
    a, b = 0.0, 700.0
    for _ in range(60):
        m = (a + b) / 2
        a, b = (m, b) if cauda(m, gl) > 0.025 else (a, m)
    return (a + b) / 2


ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument("-n", type=int, help="número de cortes esperado em cada ficheiro")
ap.add_argument("ficheiros", nargs="+")
args = ap.parse_args()

grupos = []
for f in args.ficheiros:
    nome = os.path.splitext(os.path.basename(f))[0]
    xs = [float(x) for x in re.findall(r"^corte de ([\d.]+) s", open(f).read(), re.M)]
    n = len(xs)
    print(f"== {nome}")
    print("cortes (s):", "; ".join(f"{x:.2f}" for x in xs))
    if args.n and n != args.n:
        print(f"ATENÇÃO: {n} cortes em vez de {args.n}. Ver as horas de cada um no ficheiro antes de usar a média.")
    if n < 2:
        raise SystemExit(f"n = {n}: são precisos pelo menos 2 cortes")
    m, s = st.mean(xs), st.stdev(xs)
    h = t975(n - 1) * s / math.sqrt(n)
    print(f"n = {n}   média = {m:.2f} s   desvio = {s:.2f} s   mín = {min(xs):.2f}   máx = {max(xs):.2f}")
    print(f"IC 95 %: {m:.2f} ± {h:.2f} s   [{m - h:.2f}; {m + h:.2f}]\n")
    grupos.append((nome, n, m, s))

for (n1, k1, m1, s1), (n2, k2, m2, s2) in itertools.combinations(grupos, 2):
    v1, v2 = s1 ** 2 / k1, s2 ** 2 / k2
    print(f"== {n1} - {n2} (Welch)")
    if v1 + v2 == 0:
        print("sem variação nos dois grupos: o teste não se aplica\n"); continue
    gl = (v1 + v2) ** 2 / (v1 ** 2 / (k1 - 1) + v2 ** 2 / (k2 - 1))
    d, ep = m1 - m2, math.sqrt(v1 + v2)
    p, h = 2 * cauda(abs(d) / ep, gl), t975(gl) * ep
    print(f"diferença = {d:.2f} ± {h:.2f} s (IC 95 %)   razão das médias = {m1 / m2:.1f}")
    print(f"t = {d / ep:.2f}   gl = {gl:.1f}   p {'< 0.001' if p < 0.001 else f'= {p:.3f}'}\n")
