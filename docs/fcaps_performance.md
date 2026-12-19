# FCAPS: Performance (parte C)

**Pergunta:** o NMS mostra o desempenho da rede? Quanto pesa o próprio NMS?
Avaliação do open5gs-nms (2d4dbeb) com o Open5GS 2.8.0. Cada linha tem a evidência dos pontos 5, 7 e 10.

**Resposta curta:** dá uma boa vista de conjunto, sem configuração: Prometheus e Grafana já montados, contadores do AMF, SMF, UPF e PCF, débito por DNN. Mas não alerta, mostra mal ou não mostra parte do que interessa (tráfego por omissão, falhas, tempos, a função mais carregada) e pesa mais do que o core que gere.

---

## O que funciona (vantagens)

| | Evidência |
|---|---|
| **Monitorização pronta a usar:** Prometheus (recolha de 15 s) e Grafana com dashboards já feitos, sem configurar nada | [5.2](guiao_ponto5.md) |
| **Contadores do core** do AMF, SMF, UPF e PCF: registos, autenticações, sessões PDU, fluxos QoS, associações PFCP, CPU e RAM de cada uma | [5.2](guiao_ponto5.md) |
| **Débito por DNN** no Grafana, no Traffic History e no cartão do Dashboard (de 3 em 3 s), contado na `ogstun`. Bateu certo com o iperf3 (20,8 Mbit/s) | [5.3](guiao_ponto5.md) |
| **Contorna um bug do Open5GS:** os contadores de tráfego da UPF estão sempre a 0, e o NMS mede o tráfego pela interface | [5.3](guiao_ponto5.md) |
| **A interface aguenta carga:** a API da página RAN respondeu em ~80 ms com 10, 50 e 100 UEs e mostrou os 100 | [7.1](guiao_ponto7.md) |
| **Não pesa no plano de dados:** não está no caminho dos pacotes; o débito máximo não depende dele | [7.2](guiao_ponto7.md) |
| **Mais completo do que as alternativas:** a WebUI do Open5GS e a WebConsole do Free5GC não têm métricas nenhumas | [10.2](guiao_ponto10.md) |

## O que falta ou engana (desvantagens)

| | Evidência |
|---|---|
| **Sem alarmes:** não há regras no Prometheus (`/api/v1/rules` vazio) nem alertas no Grafana. Nada avisa quando a UPF chega aos 100 % ou um contador dispara: é preciso estar a olhar | [esta secção](#notas) |
| **O tráfego não aparece por omissão:** só depois de acrescentar `dev: ogstun` ao `upf.yaml`. O `dev` é uma opção documentada do Open5GS, mas não vem na configuração de origem, e a documentação do NMS não diz que depende dele (referências em 5.3). Sem isso, Grafana, Traffic History e cartão de tráfego ficam a zero | [5.3](guiao_ponto5.md) |
| **Tráfego por subscritor** só para subscritores com IP fixo e tráfego que atravessa o PC | [5.3](guiao_ponto5.md) |
| **Sem métricas de falhas nem de tempos:** `*fail` e `rm_regtime` existem no Open5GS mas nunca têm valor. O tempo de registo teve de ser medido com scripts | [5.2](guiao_ponto5.md), [5.4](guiao_ponto5.md), [7.1](guiao_ponto7.md) |
| **A função mais carregada não tem métricas:** o SCP chegou a 41 ± 4 % de um core com 100 UEs (10 corridas) e não publica `/metrics` (nem o NRF, AUSF, UDM, UDR, NSSF, BSF). Só 4 das 12 funções são monitorizadas | [7.1](guiao_ponto7.md), [5.2](guiao_ponto5.md) |
| **Contadores errados mostrados como certos:** o SMF conta 8 sessões criadas para 4 reais e 4 fluxos QoS com 1 sessão; o painel "UPF N3 Packet Rate" mede o lado N6 | [5.2](guiao_ponto5.md), [5.3](guiao_ponto5.md) |
| **Não é tempo real:** página RAN de 30 em 30 s (um UE novo demora até ~30 s a aparecer, ~23 s na captura), Grafana 15 s, Traffic History em blocos de 5 min (20 Mbit/s apareceram como 7,4 e como uma curva com pico de 17) | [5.4](guiao_ponto5.md), [5.5](guiao_ponto5.md), [5.3](guiao_ponto5.md) |
| **Horas erradas:** tudo 5 h adiantado (container em `America/New_York`). Cruzar o NMS com o Wireshark ou com os logs dá horas diferentes | [5.1](guiao_ponto5.md) |
| **UEs fantasma contam como ativos:** 11 "sessões ativas" e 11 UEs na caixa N3 com 1 UE real | [5.4](guiao_ponto5.md) |

## Quanto pesa o NMS

| | NMS | Open5GS (12 funções) | Evidência |
|---|---|---|---|
| RAM | **~1,0 a 2,1 GB** (7 containers), conforme há quanto tempo corre: o **GenieACS**, sem uso aqui, vai de ~0,66 GB (logo após arrancar) a 1,7 GB | ~350 MB (~590 MB com o MongoDB) | [7.1](guiao_ponto7.md), [7.3](guiao_ponto7.md) |
| CPU sem nada a acontecer | backend ~15–16 % de um core (recolhas de 3, 15 e 30 s) | ~0 % | [7.1](guiao_ponto7.md), [5.5](guiao_ponto5.md) |
| CPU a registar 100 UEs | backend: média ~16 %, máximos de ~55 % (10 corridas; um pico de 85 % numa corrida) | função mais carregada (SCP): 41 ± 4 % | [7.1](guiao_ponto7.md) |
| Disco | **8,2 GB** de imagens Docker + 4 GB de cache de build | 23 MB de pacotes | [10.1](guiao_ponto10.md) |
| Tráfego na máquina | a maior parte do que passa na `lo` é gestão: o NMS, o Prometheus, os drivers do MongoDB e o GenieACS | ~100 pacotes por registo e sessão | [5.5](guiao_ponto5.md) |
| Afinações no sistema | drop-ins do systemd para as funções (CPU, `Nice=-10`, sem swap), `sysctl` (swappiness, buffers GTP-U), sem aviso | — | [ambiente do ponto 5](guiao_ponto5.md) |

## Limitações de desempenho da rede (o que o NMS ajudaria, ou não, a ver)

- **O plano de dados fica num core:** ~0,85 a 1 Gbit/s no total com 1, 5, 10 ou 20 UEs, porque a UPF do Open5GS encaminha em espaço de utilizador num só thread. O NMS mostra o débito (com `dev:`) e a CPU da UPF (`process_cpu_seconds_total`), mas não avisa nem relaciona os dois ([7.2](guiao_ponto7.md)).
- **Os registos não são o problema:** 100 UEs registados de uma vez; os atrasos que aparecem (~2,6 s) são do simulador ([7.1](guiao_ponto7.md)).
- **Comparação (10 corridas de cada):** com 50 e 100 UEs o Free5GC regista no mesmo tempo que o Open5GS (intervalos de confiança sobrepostos), mas gasta cerca do dobro da CPU, e o ponto quente passa do SCP para o NRF ([10.3](guiao_ponto10.md)).
- **Limite do método:** tudo corre no mesmo PC (core, NMS, simulador); o UERANSIM sozinho chega a ~6 cores com tráfego.

## Notas
- Alarmes: verificado a 15/12/2026 com `curl localhost:9099/api/v1/rules` (`"groups":[]`) e em `monitoring/grafana/provisioning/` (só `dashboards` e `datasources`).
- Métricas do SCP: o `scp.yaml` não tem secção `metrics` e `127.0.0.200:9090` não responde.

---

**Texto para a linha Performance da tabela FCAPS do README** (para o João Ferreira juntar):

> Prometheus e Grafana já montados, com contadores do AMF, SMF, UPF e PCF e débito por DNN. Mas: sem alarmes; o tráfego só aparece com o campo opcional `dev: ogstun` no `upf.yaml`, que a configuração de origem não traz e a documentação do NMS não refere; só 4 das 12 funções têm métricas (o SCP, a mais carregada, não); métricas de falhas e de tempo de registo vazias e contadores do SMF errados; atualização de 15 s a 5 min e horas 5 h adiantadas. A interface aguenta 100 UEs (~80 ms). Pesa mais do que o core: ~1,0 a 2,1 GB de RAM (o GenieACS sozinho vai de ~0,66 a 1,7 GB), backend com ~16 % de CPU em média e máximos de ~55 %, 8 GB de disco. O plano de dados fica em ~1 Gbit/s porque a UPF usa um só core. Detalhe em [docs/fcaps_performance.md](docs/fcaps_performance.md).
