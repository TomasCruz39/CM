# Guião do ponto 7 (desempenho e escala)

Como o core e o NMS se comportam com 10, 50 e 100 UEs (a parte "Performance").
Mesmo ambiente do [guião do ponto 5](guiao_ponto5.md) (PC do Laredo: 12 CPUs, 14 GB de RAM, kernel 7.0, Open5GS 2.8.0, UERANSIM v3.4.0-9, open5gs-nms 2d4dbeb).
**Tudo corre na mesma máquina**: o core, o NMS (7 containers), o MongoDB, o UERANSIM (gNB e UEs) e o ambiente gráfico. Os números são de um PC, não de um servidor dedicado.
**Que UPF:** todo o tráfego deste ponto passa pela **UPF do Open5GS** (`open5gs-upfd`, em espaço de utilizador). A UPF do Free5GC (que precisa do módulo de kernel `gtp5g`) não foi instalada neste PC; ver o quadro no início do [guião do ponto 10](guiao_ponto10.md).

---

## 7.1 Parte A: registo e recursos com 10, 50 e 100 UEs

### Método
[scripts/ponto7_patamar.sh](../scripts/ponto7_patamar.sh) corre os patamares seguidos com um só login:
```bash
./scripts/ponto7_patamar.sh 10 50 100     # pede a password do sudo e a do NMS; ~10 min
python3 scripts/p07_graficos.py evidencias/medicoes/p07_<data>
```
Em cada patamar:
1. Reinicia o SMF, a UPF e o AMF (nenhum UE fantasma do patamar anterior) e espera pela associação PFCP.
2. Arranca um gNB (com novas tentativas: o AMF acabado de reiniciar pode ainda não aceitar SCTP, ver notas).
3. Grava a CPU e a RAM de cada processo (Open5GS, UERANSIM, MongoDB) **a cada segundo**, a partir do `/proc` (tempo de CPU gasto entre duas leituras, em % de um core); o `docker stats` dos containers do NMS a cada ~2 s; e o tempo de resposta da API da página RAN (`/api/interface-status`) a cada 5 s.
4. 10 s de base sem UEs, depois `nr-ue -c cm-ue.yaml -i imsi-001010000000101 -n N`: **os N UEs arrancam ao mesmo tempo**, com IMSIs seguidos (os subscritores em massa do ponto 3).
5. Espera que todos tenham sessão PDU e deixa-os ligados 60 s.

Resultados: [evidencias/medicoes/p07_20261215_195730/](../evidencias/medicoes/p07_20261215_195730/): [resumo.txt](../evidencias/medicoes/p07_20261215_195730/resumo.txt), uma pasta por patamar com os dados em bruto (`processos.csv`, `docker.csv`, `api_nms.csv`, `ue.log`, `gnb.log`, tempos por UE) e os gráficos em `graficos/`.
Os gráficos são gerados a partir destes dados e do Prometheus do NMS, em vez de screenshots do Grafana: cobrem exatamente a janela de cada patamar e têm a mesma escala nos três.

### Tabela (uma só corrida, 15/12/2026)
Estes valores são **de uma única corrida**. As médias com intervalo de confiança, de 10 corridas, estão em [7.1.1](#711-repetições-10-corridas-e-intervalos-de-confiança); onde as duas diferem, valem as de 7.1.1.

| | 10 UEs | 50 UEs | 100 UEs |
|---|---|---|---|
| **UEs com sessão PDU** | 10/10 | 50/50 | 100/100 |
| Sessão PDU: mediana | 0,07 s | 0,45 s | 0,70 s |
| Sessão PDU: último UE | 0,08 s | 2,64 s | 2,65 s |
| UEs que demoraram ~2,6 s (*cell selection failure* no UERANSIM) | 0 | 12 | 15 |
| **CPU máxima** (% de um core) | | | |
| AMF | 2,8 | 17,0 | 30,1 |
| SCP | 5,7 | 30,2 | **46,1** |
| SMF | 0,9 | 9,4 | 15,1 |
| UDM | 2,8 | 13,2 | 23,5 |
| UPF | 0,9 | 0,9 | 0,9 |
| MongoDB | 3,8 | 22,7 | 32,0 |
| gNB (UERANSIM) | 1,9 | 11,3 | 23,5 |
| UEs (UERANSIM) | 1,9 | 9,3 | 11,3 |
| **RAM** (MB, base → máximo) | | | |
| AMF | 33,5 → 36,2 | 33,7 → 39,9 | 33,9 → 45,6 |
| SMF | 54,0 → 57,2 | 54,2 → 60,3 | 54,3 → 66,4 |
| SCP | 34,8 → 36,8 | 37,1 → 44,9 | 45,0 → 54,6 |
| UEs (UERANSIM) | 9,5 | 16,9 | 26,1 |
| **NMS** | | | |
| Backend: CPU média / máxima | 17,3 / **60,2** | 17,2 / **68,0** | 17,9 / **85,5** |
| GenieACS: RAM | 1671 MB | 1672 MB | 1673 MB |
| API da página RAN: média / máximo | 76 / 89 ms | 84 / 175 ms | 83 / 96 ms |
| UEs na resposta da API | 10 | 50 | 100 |

Gráficos: [tempo até à sessão PDU](../evidencias/medicoes/p07_20261215_195730/graficos/p07_registo.png), [CPU ao longo do tempo](../evidencias/medicoes/p07_20261215_195730/graficos/p07_cpu_tempo.png), [RAM ao longo do tempo](../evidencias/medicoes/p07_20261215_195730/graficos/p07_ram_tempo.png), [CPU máxima](../evidencias/medicoes/p07_20261215_195730/graficos/p07_cpu_max.png), [RAM máxima](../evidencias/medicoes/p07_20261215_195730/graficos/p07_ram_max.png), [RAM do NMS](../evidencias/medicoes/p07_20261215_195730/graficos/p07_nms_ram.png), [API do NMS](../evidencias/medicoes/p07_20261215_195730/graficos/p07_nms_api.png), [UEs no Prometheus](../evidencias/medicoes/p07_20261215_195730/graficos/p07_prometheus_ues.png).

### O que se vê
- **Nada falhou até 100 UEs.** Todos os UEs ficaram com sessão em todos os patamares. O "ponto em que algo falha" não foi atingido; o que apareceu foram atrasos, e vêm do simulador (abaixo).
- **A cauda de ~2,6 s é do UERANSIM, não do core.** Os UEs lentos são exatamente os que registaram `Cell selection failure, no suitable or acceptable cell found` (12 em 50, 15 em 100): arrancaram antes de "ouvir" o gNB simulado e só voltaram a procurar célula ~2,5 s depois. Os restantes tiveram sessão em menos de 0,75 s.
- **O core trabalha em rajadas curtas.** A CPU sobe só durante 1 a 3 s, enquanto os UEs se registam, e volta a ~0 com os UEs ligados (sem tráfego) ([gráfico](../evidencias/medicoes/p07_20261215_195730/graficos/p07_cpu_tempo.png)).
- **O SCP é a função mais carregada (46 % com 100 UEs nesta corrida; 41 ± 4 % nas 10 corridas de 7.1.1).** Todos os pedidos SBI entre funções passam por ele (cada pedido aparece duas vezes, ver a captura do ponto 5.5). Seguem-se o MongoDB (32 %), o AMF (30 %) e o UDM (23 %): é o caminho do registo e da autenticação.
- **A UPF não sente nada** (0,9 %): sem tráfego de utilizador não tem trabalho. O registo só lhe pede uma sessão PFCP por UE.
- **A RAM cresce pouco:** ~0,1 a 0,2 MB por UE no AMF, no SMF e no SCP. 100 UEs custam ~35 MB no core todo.
- **O NMS pesa mais do que o core.** O backend chega a 85 % de CPU, mais do que qualquer função do Open5GS, e tem uma média de ~17 % mesmo sem UEs a registar: são os seus próprios ciclos de recolha (ponto 5.5). O GenieACS ocupava nesta corrida ~1,7 GB de RAM sem ser usado (a 16/12, depois de reiniciar o PC, ~0,66 GB: ver 7.1.1), em qualquer caso mais do que o Open5GS todo (~350 MB nas 12 funções; ~590 MB com o MongoDB).
- **A interface continua rápida:** a API da página RAN respondeu em ~80 ms com 10, 50 ou 100 UEs (um pico de 175 ms durante o registo dos 50). Com 100 UEs a página RAN continua a carregar a lista toda.
- **No fim de cada patamar os UEs ficam fantasma:** o `nr-ue` é parado com `kill`, por isso o SMF continua com 100 sessões ([gráfico do Prometheus](../evidencias/medicoes/p07_20261215_195730/graficos/p07_prometheus_ues.png), fim da linha laranja). O reinício no início do patamar seguinte limpa-os.

### Notas
- **Registo mais rápido com `-n` do que com 1 UE.** Com 10 UEs lançados juntos a sessão PDU ficou pronta em ~0,07 s; um UE sozinho (ponto 5.4) demorava ~0,23 s, dos quais ~200 ms parados no UERANSIM (5.5). Com vários UEs no mesmo processo esse atraso não aparece. Não foi investigado porquê.
- **Ressincronização do SQN:** nesta corrida, 40 UEs no patamar de 50 e 50 no de 100 tiveram `Authentication Failure due to SQN out of range` e repetiram a autenticação (uma ida e volta a mais). São os IMSIs já usados em testes anteriores. Não é uma falha.
- `TUN failure (Bad address)` no fim de cada patamar: é o `kill` do `nr-ue` a fechar as interfaces dos UEs.
- **Corrida no arranque do gNB:** no primeiro teste o patamar de 50 falhou porque o gNB tentou ligar-se ao AMF ainda a arrancar (`SCTP could not connect: Connection refused`) e o gNB do UERANSIM não volta a tentar. O script passou a repetir até 5 vezes; no patamar de 100 precisou de 2. Os patamares de 50 e 100 foram corridos de novo e juntos à mesma pasta (`RUN=... ./scripts/ponto7_patamar.sh 50 100`).
- O `docker stats` demora ~2 s por amostra, por isso picos de CPU dos containers mais curtos do que isso podem não aparecer.

---

## 7.1.1 Repetições: 10 corridas e intervalos de confiança

### Porquê e como
Uma corrida é uma única amostra: se se repete, os números mudam (escalonamento da CPU, ordem de arranque dos UEs no simulador, outros processos do PC). Para saber se uma diferença é real, a parte A foi repetida **10 vezes, uma corrida de cada vez** (as corridas partilham o core, os IMSIs e o gNB, e correr duas ao mesmo tempo misturava as medições). Em cada patamar de cada corrida o core é reiniciado.
```bash
REPETICOES=5 LIGADOS=20 ./scripts/ponto7_patamar.sh 10 50 100                                    # corridas 1 a 5
RUN=evidencias/medicoes/p07_20261216_162629 PRIMEIRA=6 REPETICOES=5 LIGADOS=20 ./scripts/ponto7_patamar.sh 10 50 100   # 6 a 10
python3 scripts/p07_estatistica.py evidencias/medicoes/p07_20261216_162629
```
Resultados: [evidencias/medicoes/p07_20261216_162629/](../evidencias/medicoes/p07_20261216_162629/) (`corrida_1` a `corrida_10`) e [estatistica.md](../evidencias/medicoes/p07_20261216_162629/estatistica.md) (com os valores de cada corrida).

**A amostra é a corrida, não o UE.** Os 100 UEs de uma corrida registam-se ao mesmo tempo, na mesma máquina e no mesmo minuto: não são independentes (se o PC estava mais lento nesse minuto, estavam todos). De cada corrida tira-se um valor por métrica (por exemplo, a mediana dos tempos de registo dos 100 UEs), e o intervalo calcula-se sobre esses 10 valores:
IC 95 % = média ± t(0,975; n−1)·s/√n, com n = 10 e t = 2,262 (t de Student; o mesmo método do [`scripts/estatistica.py`](../scripts/estatistica.py) dos pontos 3 e 4, com uma tabela da t em vez do `scipy`).
De 5 para 10 corridas o intervalo estreita ~42 % (t/√n passa de 1,24 para 0,72); por exemplo, o registo com 100 UEs passou de ±0,128 s para ±0,059 s.

### Resultados (10 corridas, 16/12/2026)
| Média ± IC 95 % | 10 UEs | 50 UEs | 100 UEs |
|---|---|---|---|
| **Registo: mediana dos UEs** | **0,051 ± 0,007 s** | **0,208 ± 0,017 s** | **0,512 ± 0,059 s** |
| Sessão PDU: mediana dos UEs | 0,073 ± 0,007 s | 0,291 ± 0,024 s | 0,624 ± 0,070 s |
| Sessão PDU: último UE | 0,90 ± 0,88 s | 2,59 ± 0,04 s | 2,68 ± 0,05 s |
| UEs com sessão PDU | 10/10 nas 10 corridas | 50/50 | 100/100 |
| UEs com *cell selection failure* | 0 ± 1 | 8 ± 4 | 20 ± 7 |
| UEs com ressincronização do SQN | 0 | 0 | 0 |
| CPU máx. SCP | 6,3 ± 0,6 % | 23,4 ± 2,3 % | **41,0 ± 4,2 %** |
| CPU máx. AMF | 2,6 ± 0,5 % | 13,6 ± 1,3 % | 27,0 ± 3,3 % |
| CPU máx. MongoDB | 4,1 ± 0,3 % | 14,8 ± 1,6 % | 26,7 ± 2,8 % |
| CPU máx. UDM | 2,8 ± 0,5 % | 10,4 ± 1,2 % | 19,8 ± 2,0 % |
| CPU máx. SMF | 2,0 ± 0,5 % | 8,6 ± 0,9 % | 13,3 ± 1,4 % |
| CPU máx. UDR | 1,5 ± 0,4 % | 5,7 ± 0,6 % | 10,8 ± 1,2 % |
| CPU máx. NRF | 0,4 ± 0,3 % | 0,1 ± 0,2 % | 0,3 ± 0,3 % |
| CPU máx. UPF | 0,5 ± 0,3 % | 1,0 ± 0,2 % | 1,8 ± 0,2 % |
| CPU máx. gNB / UEs (UERANSIM) | 2,1 / 1,9 % | 8,9 / 6,8 % | 21,2 / 11,9 % |
| RAM máx. AMF / SMF / SCP | 36,0 / 56,8 / 49,7 MB | 39,7 / 60,3 / 50,5 MB | 43,8 / 62,6 / 52,7 MB |
| NMS backend: CPU média / máxima | 15,9 ± 1,7 / 56,7 ± 4,8 % | 15,0 ± 1,2 / 55,6 ± 4,7 % | 16,0 ± 1,4 / 53,2 ± 6,6 % |
| NMS GenieACS: RAM | 661 ± 13 MB | 662 ± 13 MB | 663 ± 13 MB |
| API da página RAN: média | 73 ± 6 ms | 78 ± 3 ms | 75 ± 5 ms |

### O que se conclui
- **O tempo de registo cresce com o número de UEs, e a diferença é significativa:** os intervalos de 10, 50 e 100 UEs não se sobrepõem (0,044–0,058 s, 0,191–0,225 s e 0,453–0,571 s). Com os UEs a chegar todos ao mesmo tempo, as mensagens fazem fila nas funções do registo (SCP, AMF, UDM, MongoDB).
- **A primeira corrida (7.1) estava enviesada pela ressincronização do SQN.** Nela, 40 UEs com 50 e 50 com 100 repetiram a autenticação, e a mediana com 50 UEs deu 0,32 s, **acima** do intervalo das 10 corridas (0,191–0,225 s). Nas 10 corridas não houve nenhuma ressincronização (os contadores SQN já estavam acertados de testes anteriores). Só repetindo se via que aquela corrida era um caso particular.
- **O "último UE" não é um bom indicador do tempo típico:** com 10 UEs dá 0,90 ± 0,88 s porque em 3 das 10 corridas (4, 7 e 9) houve UEs que falharam a seleção de célula no simulador e só ficaram prontos aos 2,5–2,7 s; nas outras 7 todos acabaram em 0,3 s ou menos. Um valor raro e grande alarga muito o intervalo. Para o tempo típico usa-se a mediana.
- **O SCP é a função mais carregada (41 ± 4 % com 100 UEs);** os 46 % da corrida de 7.1 estão dentro da variação. O NRF fica a ~0 %: com SCP, as funções não lhe perguntam a cada pedido.
- **O backend do NMS gasta ~15–16 % de um core qualquer que seja o número de UEs**, com máximos de ~55 %: o custo é dos ciclos de recolha, não da carga da rede. Os 85 % de 7.1 foram um pico dessa corrida.
- **A API da página RAN não abranda** com 100 UEs (~75 ms, sem diferença significativa entre 10, 50 e 100).
- **A RAM do GenieACS depende de há quanto tempo está a correr:** ~660 MB a 16/12 (depois de o PC ter sido reiniciado) contra 1673 MB a 15/12. O NMS inteiro (7 containers) ocupou **~1,0 GB** a 16/12 contra **~2,1 GB** a 15/12 (soma do `docker stats`). Nos dois casos é mais do que o Open5GS (~350 MB nas 12 funções).

### Os UEs mais lentos (~2,6 s): simulador ou core?
Em todos os patamares há UEs que só ficam registados aos ~2,6 s, quando a mediana é de 0,05 a 0,5 s. A dúvida é se esse tempo é gasto no core ou no simulador. O `ue.log` do UERANSIM (nível debug) diz, para cada UE, quando falhou a procurar a célula, quando enviou o pedido de registo ao core e quando recebeu a aceitação. Um UE lento da corrida 1, com 100 UEs:

```
16:28:02.836  [rrc] Suitable cell selection failed in [1] cells. ... [1] no SI ...
16:28:02.836  [rrc] Cell selection failure, no suitable or acceptable cell found
16:28:05.336  [rrc] Selected cell plmn[001/01] tac[1] category[SUITABLE]
16:28:05.336  [nas] Sending Initial Registration          ← primeira mensagem para o core
16:28:05.342  [nas] Authentication Request received
16:28:05.361  [nas] Registration accept received          ← 25 ms depois do pedido
```

"no SI": o UE arrancou antes de receber a *System Information* do gNB (a mensagem em que a célula se anuncia), por isso não a pôde escolher. Espera e tenta de novo. **Durante os 2,5 s o UE não contacta o core.**

[scripts/p07_ues_lentos.py](../scripts/p07_ues_lentos.py) faz esta separação para todos os UEs das 10 corridas (lento = mais de 1,5 s desde a primeira linha do UE no log até ao *Registration accept*):

```bash
python3 scripts/p07_ues_lentos.py evidencias/medicoes/p07_20261216_162629
```

| UEs por corrida | UEs com falha (10 corridas) | Espera no simulador (mediana, mín.–máx.) | Tempo no core dos UEs com falha (mediana) | UEs sem falha | Tempo no core dos UEs sem falha (mediana) | Lentos com falha | Lentos sem falha |
|---|---|---|---|---|---|---|---|
| 10 | 4 | 2,499 s (2,498–2,500) | 19 ms | 96 | 43 ms | 4 | **0** |
| 50 | 81 | 2,500 s (2,494–2,501) | 43 ms | 419 | 185 ms | 81 | **0** |
| 100 | 196 | 2,500 s (2,489–2,506) | 98 ms | 804 | 431 ms | 196 | **0** |

"Tempo no core" = de *Sending Initial Registration* a *Registration accept received*, visto do UE.

- **Todos os UEs lentos falharam a seleção de célula, e nenhum UE sem falha foi lento** (1500 UEs ao todo).
- **A espera é sempre de 2,5 s** (entre 2,489 e 2,506 s), qualquer que seja a carga: é um temporizador do UERANSIM antes de voltar a procurar a célula, não uma fila no core. Uma fila cresceria com o número de UEs.
- **Os UEs lentos até passam menos tempo no core** (98 contra 431 ms com 100 UEs): quando enviam o pedido, os outros já se registaram e a fila esvaziou.
- Conclusão: os ~2,6 s são **2,5 s de espera no simulador + o registo normal**. O tempo que é do core é a mediana da tabela (0,05 a 0,5 s).
- **Limitação:** os `ue.log` não estão no repositório (o `.gitignore` exclui `*.log`), por isso o script só corre no PC onde as medições foram feitas. O exemplo de log acima e a tabela ficam aqui como registo.

---

## 7.2 Parte B: débito com vários UEs ao mesmo tempo

### Método
[scripts/ponto7_iperf.sh](../scripts/ponto7_iperf.sh):
```bash
./scripts/ponto7_iperf.sh            # 1, 5, 10 e 20 UEs; pede a password do sudo; ~5 min
python3 scripts/p07_graficos_iperf.py evidencias/medicoes/p07_iperf_<data>
```
1. Reinicia o SMF, a UPF e o AMF e arranca um gNB (como na parte A).
2. Liga 20 UEs (`nr-ue -n 20`, IMSIs 101 a 120) e arranca 20 servidores iperf3 no PC, em 10.45.0.1 (portas 5301 a 5320), do outro lado da UPF.
3. Para cada nível (1, 5, 10, 20 UEs) e cada sentido: K clientes iperf3 ao mesmo tempo, cada um no namespace do seu UE, **TCP sem limite** (`-b 0`), 20 s. Uplink = UE → PC, downlink = PC → UE (`-R`).
4. Grava a CPU de cada processo a cada segundo, incluindo os iperf3.

O caminho de cada pacote: UE (UERANSIM) → gNB (UERANSIM) → GTP-U → **UPF** → `ogstun` → 10.45.0.1, e o inverso no downlink. Todos os processos estão na mesma máquina (12 CPUs).
Os subscritores em massa têm AMBR de 1 Gbps por UE (aplicado pelo gNB do UERANSIM, ver [guião 3-4, 4.4](guiao_ponto3_4.md)).

Resultados: [evidencias/medicoes/p07_iperf_20261215_201530/](../evidencias/medicoes/p07_iperf_20261215_201530/) ([resumo.txt](../evidencias/medicoes/p07_iperf_20261215_201530/resumo.txt), `niveis.csv`, `processos.csv`, o JSON de cada cliente em `json/`).

### Tabela
| UEs em paralelo | Uplink total | Downlink total | UPF (CPU) | UEs UERANSIM (CPU) | gNB UERANSIM (CPU) | iperf3 (CPU) |
|---|---|---|---|---|---|---|
| 1 | 1008 Mbit/s | 867 Mbit/s | 92 / 97 % | 181 / 268 % | 258 / 261 % | 37 / 41 % |
| 5 | 868 Mbit/s | 952 Mbit/s | 93 / 99 % | 277 / 327 % | 263 / 283 % | 51 / 39 % |
| 10 | 822 Mbit/s | 833 Mbit/s | 94 / 98 % | 299 / 321 % | 253 / 275 % | 54 / 40 % |
| 20 | 854 Mbit/s | 838 Mbit/s | 88 / 98 % | 347 / 342 % | 248 / 268 % | 56 / 36 % |

CPU = média durante o teste (uplink / downlink), em % de um core: 100 % = um core cheio. Todos os clientes terminaram sem erros (72 JSON).
Gráficos: [débito](../evidencias/medicoes/p07_iperf_20261215_201530/graficos/p07b_debito.png), [CPU por processo](../evidencias/medicoes/p07_iperf_20261215_201530/graficos/p07b_cpu.png), [CPU ao longo do tempo](../evidencias/medicoes/p07_iperf_20261215_201530/graficos/p07b_cpu_tempo.png).

### O que se vê
- **O débito total não sobe com mais UEs:** ~0,82 a 1,0 Gbit/s com 1, 5, 10 ou 20 UEs. Com 5 UEs o AMBR deixaria passar 5 Gbps, por isso o limite não é o AMBR: é a máquina.
- **A UPF está sempre num core cheio** (88 a 99 %, máximo 102 %) em todos os testes, desde 1 UE ([gráfico](../evidencias/medicoes/p07_iperf_20261215_201530/graficos/p07b_cpu_tempo.png)). O encaminhamento da UPF do Open5GS é feito em espaço de utilizador por **um único thread**: cada pacote GTP-U sobe do kernel para o processo e volta a descer. Um processo que não passa dos 100 % com o débito parado é um processo limitado por um só core.
- **O UERANSIM gasta muito mais CPU do que a UPF:** os UEs simulados 1,8 a 3,5 cores e o gNB ~2,5 cores, mas usam vários threads, por isso não estão presos a um core. Em conjunto, o simulador consome ~5 a 6 cores dos 12 da máquina.
- **O core de controlo não participa:** AMF, SMF e MongoDB a ~0 % durante os testes (o tráfego de utilizador só passa pela UPF).
- Com 1 UE em uplink chegou a 1008 Mbit/s, que é também o AMBR (1 Gbps): nesse caso os dois limites coincidem.
- A UPF já vem afinada pelo NMS (`CPUAffinity=0,2-6`, `Nice=-10`, buffers GTP-U maiores, ver ambiente no [guião do ponto 5](guiao_ponto5.md)). Mesmo assim fica num core.

### Notas
- A CPU é medida por processo, não por thread. A UPF é single-thread no encaminhamento, por isso os seus 100 % são um core cheio. Não se sabe se algum thread do gNB do UERANSIM (por exemplo o do GTP-U) também estava cheio: com ~250 % no processo, isso não se vê.
- TCP e não UDP: o TCP ajusta-se sozinho ao que o caminho aguenta, por isso mede o débito útil máximo. A perda e a latência a um débito imposto (UDP) e o ping sob carga estão no [7.2.1](#721-tipos-de-tráfego-tcp-udp-e-latência-sob-carga-5-corridas).
- Os iperf3 (clientes e servidores) também correm na mesma máquina e gastam 0,4 a 0,6 cores.

## 7.2.1 Tipos de tráfego: TCP, UDP e latência sob carga (5 corridas)

### Porquê
O TCP da parte B mostra o débito máximo, mas esconde os problemas: quando a fila cresce, abranda sozinho (controlo de congestionamento). Para ver o que acontece **perto do limite** juntaram-se mais dois tipos de tráfego:
- **UDP a um débito imposto** (200 a 1200 Mbit/s no total): o UDP não abranda, por isso mostra a **perda** e o **jitter**;
- **ping durante cada teste**: mostra quanto tempo um pacote pequeno espera na **fila** atrás do tráfego (*bufferbloat*).

### Método
[scripts/p07_trafego.sh](../scripts/p07_trafego.sh), 5 corridas (16/12/2026, 18:24 a 20:55), uma de cada vez:
1. Reinicia o SMF, a UPF e o AMF, arranca o gNB e liga **21 UEs** (IMSIs 101 a 121): 20 geram carga, o 21.º só faz ping.
2. Arranca 20 servidores iperf3 em 10.45.0.1 (portas 5301 a 5320), do outro lado da UPF do Open5GS.
3. Corre os testes, cada um em uplink e downlink (`-R`):
   - **repouso**: só o ping, 10 s;
   - **TCP**: 1, 5, 10 e 20 UEs em paralelo, 15 s;
   - **UDP**: 10 UEs, total de 200, 400, 600, 800, 1000 e 1200 Mbit/s repartido por eles (`-u -b <total/10>M -l 1200`), 10 s.
4. Durante **cada** teste, o 21.º UE faz ping a 10.45.0.1 de 100 em 100 ms, e a CPU de cada processo é amostrada (`processos.csv`).

```bash
REPETICOES=5 ./scripts/p07_trafego.sh
python3 scripts/p07_trafego_estatistica.py evidencias/medicoes/p07_trafego_20261216_182435
```
Resultados: [evidencias/medicoes/p07_trafego_20261216_182435/](../evidencias/medicoes/p07_trafego_20261216_182435/) ([estatistica.md](../evidencias/medicoes/p07_trafego_20261216_182435/estatistica.md), com os valores de cada corrida).

A estatística é a do [7.1.1](#711-repetições-10-corridas-e-intervalos-de-confiança): a amostra é a corrida, IC 95 % pela t de Student com n = 5. Os débitos são recalculados a partir dos JSON do iperf3 e **não contam os clientes que terminaram com erro** (ver "Notas").

### Resultados (média ± IC 95 %, 5 corridas)

**TCP** (o débito é o total dos UEs):
| UEs | Uplink (Mbit/s) | Ping uplink (mediana, ms) | Downlink (Mbit/s) | Ping downlink (mediana, ms) |
|---|---|---|---|---|
| 1 | 954 ± 200 | 3,5 ± 4,1 | 944 ± 88 | 20 ± 13 |
| 5 | 961 ± 110 | 14,2 ± 1,4 | 920 ± 120 | 108 ± 12 |
| 10 | 926 ± 110 | 16,5 ± 2,4 | 917 ± 62 | 105 ± 6 |
| 20 | 907 ± 82 | 19,5 ± 1,9 | 916 ± 71 | 112 ± 5 |

Ping em repouso: **1,36 ± 0,46 ms**.

**UDP** (10 UEs; "recebido" é o total do lado de quem recebe):
| Taxa pedida (Mbit/s) | Uplink recebido | Perda % | Ping (mediana, ms) | Downlink recebido | Perda % | Ping (mediana, ms) | Clientes com erro |
|---|---|---|---|---|---|---|---|
| 200 | 200 | 0 | 0,22 ± 0,02 | 200 | 0 | 0,22 ± 0,01 | 0/50 |
| 400 | 400 | 0 | 0,28 ± 0,03 | 400 | 0 | 0,29 ± 0,05 | 0/50 |
| 600 | 586 ± 25 | 0,05 ± 0,08 | 309 ± 620 | 598 ± 5 | 0,2 ± 0,7 | 3,9 ± 8,4 | 0/50 |
| 800 | 670 ± 150 | 0,8 ± 1,6 | 1748 ± 2800 | 737 ± 75 | 1,2 ± 1,4 | 24 ± 36 | 3/50 |
| 1000 e 1200 | saturado, ver "Notas" | | | | | | 14/50 em cada |

CPU (mediana durante o teste, média das 5 corridas; 100 % = um core):
| Teste | UPF do Open5GS | UEs (`nr-ue`) | gNB (`nr-gnb`) |
|---|---|---|---|
| TCP, 20 UEs, uplink / downlink | 89 % / 98 % | 339 % / 359 % | 248 % / 279 % |
| UDP 200, uplink / downlink | 14 % / 22 % | 84 % / 78 % | 54 % / 52 % |
| UDP 400, uplink / downlink | 28 % / 47 % | 190 % / 199 % | 108 % / 122 % |
| UDP 600, uplink / downlink | 56 % / 80 % | 430 % / 349 % | 173 % / 165 % |
| UDP 800, uplink / downlink | 58 % / 89 % | 516 % / 472 % | 173 % / 183 % |

### O que se conclui
- **TCP: o número de UEs não muda o total** (~0,9 a 0,96 Gbit/s, intervalos sobrepostos), com a UPF do Open5GS num core cheio (89 a 99 %). Confirma a parte B com 5 repetições.
- **O TCP enche a fila.** O ping sobe de 1,4 ms em repouso para **~105 a 112 ms** com TCP no downlink (5 ou mais UEs) e para 14 a 20 ms no uplink. É *bufferbloat*: o TCP só abranda quando a fila já está cheia, e o ping espera atrás dela. A diferença entre sentidos indica que a fila maior está no caminho do downlink (UPF → gNB → UE); qual dos buffers é não foi medido.
- **UDP até 400 Mbit/s: tudo passa**, sem perda, jitter abaixo de 0,05 ms e ping de ~0,2 ms.
- **UDP a 600 Mbit/s é o joelho.** A perda continua quase nula, mas em 2 das 5 corridas o ping no uplink subiu para 387 e 1154 ms (nas outras ficou abaixo de 2 ms). Um IC tão largo não quer dizer poucas amostras: quer dizer que o sistema está instável neste ponto e umas corridas caem na saturação e outras não.
- **A partir de 800 Mbit/s está saturado:** pings que chegam aos segundos, perda média entre 0,2 e 2,7 % (muito variável entre corridas) e clientes iperf3 que falham.
- **O UDP satura antes do TCP** (~600 contra ~950 Mbit/s), e no uplink **não é a UPF que limita**: fica a ~56–58 % de um core, enquanto os UEs simulados sobem para 4 a 5 cores e o gNB fica parado em ~170 % a partir de 600 Mbit/s. O provável limite é o **UERANSIM** (um gNB que deixa de crescer sugere um thread dele cheio; a CPU não foi medida por thread). No downlink a UPF já chega a 80–89 %. Ou seja: **com UDP, este PC mede sobretudo o simulador**.
- **Curiosidade: o ping em repouso (1,36 ± 0,46 ms) é mais lento do que com UDP a 200 Mbit/s (0,22 ± 0,02 ms)**, nas 5 corridas e com intervalos que não se sobrepõem. **Hipótese, não verificada:** com o PC parado, os cores e os threads do UERANSIM adormecem (estados de poupança de energia do CPU, *C-states*) e cada ping tem de os acordar; com tráfego constante já estão acordados.

### Notas
- **Clientes iperf3 com erro.** A 800 Mbit/s ou mais, alguns clientes UDP terminam com `unable to send control message` (3 de 50 a 800; 14 de 50 a 1000 e a 1200). O iperf3 usa uma ligação TCP de controlo, e com a rede saturada até essa ligação deixa de passar. Os clientes que funcionaram enviaram a sua parte certa; os que falharam são excluídos. Por isso a 1000 e 1200 Mbit/s o total já não corresponde à taxa pedida e esses testes servem só para mostrar a saturação.
- Pela mesma razão, cada teste UDP a 1000 e 1200 Mbit/s demorou ~2 min em vez de 10 s (os clientes esperam até desistir), e cada corrida ~25 min.
- O `testes.csv` de cada corrida foi escrito durante o teste e conta os clientes com erro como válidos; os números certos são os do `estatistica.md`.
- Tudo na mesma máquina: UEs, gNB, core, iperf3 e ping partilham os 12 CPUs.

---

## 7.3 Onde está o estrangulamento e quanto pesa o NMS

| Carga | O que limita | Evidência |
|---|---|---|
| **Registos** (10 a 100 UEs de uma vez) | Nada no core. O tempo de registo cresce com os UEs (fila nas funções), e o atraso maior é do **simulador**: UEs que arrancam antes de ver a célula do gNB esperam ~2,5 s | 100/100 UEs com sessão nas 10 corridas; mediana 0,512 ± 0,059 s com 100 UEs; os UEs lentos são os de `Cell selection failure`; o core no máximo a 41 ± 4 % de um core (SCP) em rajadas de 1 a 3 s (7.1.1) |
| **Tráfego** (1 a 20 UEs com iperf3) | A **UPF em espaço de utilizador**, num só core: ~0,85 a 1 Gbit/s no total, qualquer que seja o número de UEs | UPF a 88-99 % em todos os testes, débito total constante (5 corridas no 7.2.1); o ping sobe de 1,4 ms para ~110 ms no downlink (*bufferbloat*) |
| **UDP a débito imposto** (10 UEs) | Até 400 Mbit/s nada; o joelho é a **~600 Mbit/s**, e no uplink o limite provável é o **UERANSIM**, não a UPF | Sem perda até 600; ping de segundos a partir de 600–800; UPF a ~57 % no uplink, UEs simulados a 4–5 cores (7.2.1) |

- **Comparação com o Free5GC:** com 50 e 100 UEs não há diferença significativa no tempo de registo, mas o Free5GC gasta cerca do dobro da CPU ([10.3](guiao_ponto10.md)).
- **Funções de controlo:** o SCP é a mais carregada no registo (todas as mensagens SBI passam por ele), seguido do MongoDB, do AMF e do UDM. Com 100 UEs ficam longe do limite.
- **O simulador** é o maior consumidor de CPU da máquina (até ~6 cores com tráfego) e é responsável pelas caudas de ~2,6 s no registo e pelos ~200 ms de um UE sozinho (ponto 5.5). Medir o Open5GS com o UERANSIM no mesmo PC mede também o UERANSIM.
- **O NMS:**
  - o backend usa ~15–16 % de um core **qualquer que seja o número de UEs** (as recolhas de 3, 15 e 30 s, ponto 5.5), com máximos de ~55 % (10 corridas; um pico de 85 % numa corrida isolada): mais do que qualquer função do Open5GS (SCP no máximo 41 ± 4 %);
  - os 7 containers ocupam **~1,0 a 2,1 GB** de RAM conforme há quanto tempo correm, sobretudo por causa do **GenieACS** (~0,66 GB a 16/12, logo após reiniciar o PC; 1,7 GB a 15/12), que não é usado; o Open5GS inteiro ocupa ~350 MB (~590 MB com o MongoDB);
  - a interface continuou rápida: ~80 ms de resposta da API com 100 UEs;
  - o NMS não aparece no caminho dos pacotes: não afeta o débito.

Em resumo: neste PC, o Open5GS aguenta 100 registos sem esforço, o plano de dados fica limitado a ~1 Gbit/s por a UPF usar um só core, e o NMS gasta mais recursos do que o core que gere.

---

## 7.4 Falta
- [x] Parte A: 10, 50 e 100 UEs, tabela e gráficos.
- [x] Parte B: iperf3 em vários UEs.
- [x] Tipos de tráfego (TCP, UDP, ping sob carga), 5 corridas com IC 95 % (7.2.1).
- [x] Onde está o estrangulamento e quanto pesa o NMS.
