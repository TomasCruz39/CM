# Estatística dos pontos 3 e 4

Gerado por `scripts/estatistica.py` em 2026-12-15 19:05. IC 95 % = média ± t(0,975; n−1)·s/√n. Tudo a partir dos ficheiros em `evidencias/medicoes/`.

## Ponto 3: criar 100 subscritores

| Método | Média (s) | Desvio (s) | IC 95 % (s) | n | Fonte |
|---|---|---|---|---|---|
| `mongosh` (`insertMany`) | 0.609 | 0.061 | ± 0.051 | 8 | script, ao ms |
| NMS, *Import CSV* | 0.866 | 0.186 | ± 0.462 | 3 | registos do NMS, ao ms |
| NMS, *SIM Generator* | 1.187 | 0.181 | ± 0.190 | 6 | registos do NMS, ao ms |
| `open5gs-dbctl` | 59.0 | 1.1 | ± 1.8 | 4 | script, ao ms |
| WebUI, pedido do SAVE por script (sem a pessoa) | 1.453 | 0.165 | ± 0.205 | 5 | `scripts/webui_100.py`, ao µs |
| WebUI à mão, **por subscritor** | 8.9 | 2.5 | ± 1.7 | 11 | hora de gravação no MongoDB (1 s) |

WebUI para 100: 14.8 min (IC 95 %: 12.1 a 17.6 min), assumindo o mesmo ritmo nos 100.

## Ponto 4: débito por UE (Mbps)

Fontes: `p04_estatistica_open5gs_20261215_174724.csv`, `p04_estatistica_free5gc_20261215_182044.csv`.

### Open5GS

| UE (AMBR UL/DL) | Teste | Média | Desvio | IC 95 % | n |
|---|---|---|---|---|---|
| UE11 (10/20) | TCP UL | 10.45 | 0.05 | ± 0.04 | 10 |
| UE11 (10/20) | TCP DL | 20.96 | 0.11 | ± 0.08 | 10 |
| UE11 (10/20) | UDP UL a 2×AMBR: gNB → UPF | 11.35 | 0.00 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: **UPF → gNB** | 42.14 | 0.01 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: gNB → UE | 22.87 | 0.00 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: recebido | 21.53 | 0.05 | ± 0.03 | 10 |
| UE12 (100/200) | TCP UL | 105.00 | 0.82 | ± 0.58 | 10 |
| UE12 (100/200) | TCP DL | 211.80 | 0.42 | ± 0.30 | 10 |
| UE12 (100/200) | UDP UL a 2×AMBR: gNB → UPF | 113.49 | 0.01 | ± 0.01 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: **UPF → gNB** | 421.50 | 0.09 | ± 0.07 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: gNB → UE | 228.66 | 0.04 | ± 0.03 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: recebido | 215.50 | 0.53 | ± 0.38 | 10 |
| UE21 (1/2) | TCP UL | 1.01 | 0.06 | ± 0.04 | 10 |
| UE21 (1/2) | TCP DL | 2.03 | 0.06 | ± 0.04 | 10 |
| UE21 (1/2) | UDP UL a 2×AMBR: gNB → UPF | 1.14 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: **UPF → gNB** | 4.22 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: gNB → UE | 2.29 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: recebido | 2.15 | 0.00 | ± 0.00 | 10 |

### Free5GC

| UE (AMBR UL/DL) | Teste | Média | Desvio | IC 95 % | n |
|---|---|---|---|---|---|
| UE11 (10/20) | TCP UL | 10.44 | 0.05 | ± 0.04 | 10 |
| UE11 (10/20) | TCP DL | 20.99 | 0.13 | ± 0.09 | 10 |
| UE11 (10/20) | UDP UL a 2×AMBR: gNB → UPF | 11.35 | 0.00 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: **UPF → gNB** | 42.15 | 0.01 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: gNB → UE | 22.87 | 0.00 | ± 0.00 | 10 |
| UE11 (10/20) | UDP DL a 2×AMBR: recebido | 21.53 | 0.05 | ± 0.03 | 10 |
| UE12 (100/200) | TCP UL | 105.00 | 0.82 | ± 0.58 | 10 |
| UE12 (100/200) | TCP DL | 211.20 | 1.32 | ± 0.94 | 10 |
| UE12 (100/200) | UDP UL a 2×AMBR: gNB → UPF | 113.49 | 0.02 | ± 0.01 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: **UPF → gNB** | 421.51 | 0.07 | ± 0.05 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: gNB → UE | 228.67 | 0.05 | ± 0.04 | 10 |
| UE12 (100/200) | UDP DL a 2×AMBR: recebido | 215.30 | 0.48 | ± 0.35 | 10 |
| UE21 (1/2) | TCP UL | 0.97 | 0.05 | ± 0.04 | 10 |
| UE21 (1/2) | TCP DL | 2.01 | 0.05 | ± 0.03 | 10 |
| UE21 (1/2) | UDP UL a 2×AMBR: gNB → UPF | 1.14 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: **UPF → gNB** | 4.22 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: gNB → UE | 2.29 | 0.00 | ± 0.00 | 10 |
| UE21 (1/2) | UDP DL a 2×AMBR: recebido | 2.15 | 0.00 | ± 0.00 | 10 |

### Open5GS vs Free5GC (teste t de Welch)

| UE | Teste | Open5GS | Free5GC | Diferença | p | Significativa (α = 0,05)? |
|---|---|---|---|---|---|---|
| UE11 | TCP UL | 10.45 | 10.44 | +0.01 | 0.673 | não |
| UE11 | TCP DL | 20.96 | 20.99 | -0.03 | 0.579 | não |
| UE12 | TCP UL | 105.00 | 105.00 | +0.00 | 1.000 | não |
| UE12 | TCP DL | 211.80 | 211.20 | +0.60 | 0.198 | não |
| UE21 | TCP UL | 1.01 | 0.97 | +0.03 | 0.196 | não |
| UE21 | TCP DL | 2.03 | 2.01 | +0.02 | 0.356 | não |

## Ponto 4: latência (RTT do ping, ms)

| Core | Caminho | Média | Desvio | IC 95 % | n |
|---|---|---|---|---|---|
| Open5GS | UE11 → UE12 (mesmo gNB) | 2.123 | 0.598 | ± 0.119 | 100 |
| Open5GS | UE12 → UE21 (gNBs diferentes) | 2.065 | 0.529 | ± 0.105 | 100 |
| Open5GS | UE11 → 8.8.8.8 | 18.899 | 3.561 | ± 0.707 | 100 |
| Free5GC | UE11 → UE12 (mesmo gNB) | 2.056 | 0.485 | ± 0.096 | 100 |
| Free5GC | UE12 → UE21 (gNBs diferentes) | 1.986 | 0.520 | ± 0.103 | 100 |
| Free5GC | UE11 → 8.8.8.8 | 18.997 | 6.245 | ± 1.239 | 100 |

## Ponto 4: varrimento do AMBR do UE11 (Open5GS, UL = DL, Mbps)

| AMBR | TCP DL | UDP DL: UPF → gNB | UDP DL: recebido | UPF → gNB ÷ AMBR |
|---|---|---|---|---|
| 1 | 0.94 ± 0.00 | 2.11 ± 0.00 | 0.99 ± 0.01 | 2.11 |
| 5 | 4.82 ± 0.29 | 10.54 ± 0.00 | 4.96 ± 0.04 | 2.11 |
| 10 | 9.63 ± 0.53 | 21.08 ± 0.01 | 9.98 ± 0.02 | 2.11 |
| 20 | 19.54 ± 1.01 | 42.14 ± 0.01 | 19.76 ± 0.11 | 2.11 |
| 50 | 48.48 ± 2.63 | 105.38 ± 0.01 | 49.78 ± 0.44 | 2.11 |
| 100 | 97.70 ± 5.88 | 210.76 ± 0.06 | 98.96 ± 1.18 | 2.11 |
| 200 | 196.60 ± 10.00 | 421.54 ± 0.12 | 197.00 ± 0.00 | 2.11 |

(média ± meia-largura do IC 95 %; oferecido em UDP = 2 × AMBR)

![Varrimento do AMBR](../graficos/p04_varrimento_ambr.png)

![Latência](../graficos/p04_latencia.png)

