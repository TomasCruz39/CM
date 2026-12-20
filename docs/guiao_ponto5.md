# Guião do ponto 5 (monitorização em tempo real)

O que o NMS mostra em cada página, de onde vem cada dado, que métricas existem e o que não aparece.
Parte do estado final do ponto 2 ([README_SETUP](../README_SETUP.md), passos 1 a 10), com 1 gNB e 1 UE (IMSI 001010000000001).
Os comandos correm na pasta do projeto.

**Ambiente** (PC do Laredo): Ubuntu com kernel 7.0, Open5GS 2.8.0, UERANSIM v3.4.0-9 (02672fc8), open5gs-nms em 2d4dbeb.
Neste kernel a UPF não arrancava (`ioctl() failed : dev[/dev/net/tun] ... Operation not permitted` e `tun_open(dev:ogstun) failed` no `upf.log`), e todas as sessões PDU eram recusadas com `NETWORK_FAILURE` (`No associated UPF` no `smf.log`).
Corrigido dando à UPF a capacidade `CAP_NET_ADMIN` (não está nos scripts do setup):
```bash
sudo mkdir -p /etc/systemd/system/open5gs-upfd.service.d && printf '[Service]\nAmbientCapabilities=CAP_NET_ADMIN\nCapabilityBoundingSet=CAP_NET_ADMIN\n' | sudo tee /etc/systemd/system/open5gs-upfd.service.d/20-tun-cap.conf
sudo systemctl daemon-reload && sudo systemctl reset-failed open5gs-upfd && sudo systemctl restart open5gs-upfd open5gs-smfd
```
Na mesma pasta o NMS deixou `10-nms-cpu.conf` (CPUAffinity, `Nice=-10`) e `10-nms-memory.conf` (`MemorySwapMax=0`), e criou `/etc/sysctl.d/99-open5gs-dataplane-memory.conf` (swappiness) e `99-open5gs-gtpu-buffers.conf` (buffers dos sockets GTP-U): o desempenho medido já vem afinado pelo NMS. (O `99-open5gs.conf`, com o `ip_forward`, é do nosso `setup_ponto1.sh`.)

### O que a parte C mudou no sistema
A parte C avalia o NMS como ele vem: não se altera o código do NMS nem se corrigem os problemas encontrados, só se documentam.
Só se mexe no sistema quando, sem isso, não dá para medir. Cada alteração tem o motivo e a forma de a desfazer:

| Alteração | Porquê | Secção | Desfazer |
|---|---|---|---|
| `CAP_NET_ADMIN` para a UPF (`/etc/systemd/system/open5gs-upfd.service.d/20-tun-cap.conf`) | Sem isto a UPF não arranca neste kernel e não há sessões PDU | Ambiente | `sudo rm /etc/systemd/system/open5gs-upfd.service.d/20-tun-cap.conf && sudo systemctl daemon-reload && sudo systemctl restart open5gs-upfd` (a UPF volta a não arrancar neste PC) |
| `dnn: internet` e `dev: ogstun` na sessão IPv4 do `/etc/open5gs/upf.yaml` ([configs/open5gs/ponto5/upf.yaml](../configs/open5gs/ponto5/upf.yaml)) | Sem isto o NMS não mede tráfego, e o ponto 5 pede o Grafana com tráfego | 5.3 | `sudo cp configs/open5gs/original/upf.yaml /etc/open5gs/upf.yaml && sudo systemctl restart open5gs-upfd` |
| 100 subscritores no MongoDB (IMSIs 001010000000101 a …200) | Cada medição do 5.4 precisa de um IMSI que o NMS nunca viu. Servem também o ponto 7 | 5.4 | `./scripts/subscritores_massa.sh apagar` |
| Reinício do AMF, SMF e UPF depois do 5.4 | Limpar os 10 UEs fantasma dos testes | 5.4 | (não é preciso) |

Nada disto altera o NMS: o NMS lê o `upf.yaml` e os subscritores, como faria em qualquer instalação.
As afinações do NMS (CPU, swap, sysctl) não foram feitas por nós: vêm com o NMS e ficaram como ele as deixou.

---

## 5.1 Páginas do NMS

O NMS tem mais de 30 páginas no menu, mas só 7 são de monitorização 5G. As outras são de 2G, 3G, 4G, IMS/VoLTE, SMS, SAS, DNS, etc., que aqui não existem.

| Página | O que mostra | De onde vem | Screenshot |
|---|---|---|---|
| **Dashboard** | Resumo: funções a correr, subscritores, PLMN, UEs, tráfego GTP-U | Lista de funções: systemd. Cartões: várias fontes (MongoDB, configuração, métricas) | [antes do F5](../evidencias/screenshots/p05_01_dashboard_antes_f5.png), [depois do F5](../evidencias/screenshots/p05_01_dashboard_depois_f5.png) |
| **Topology** | Desenho fixo da rede 4G/5G com cores de estado. Caixas com N2/N3 e sessões 5G ativas (IP e IMSI) | systemd e AMF/SMF | [p05_02](../evidencias/screenshots/p05_02_topology.png) |
| **RAN Network** | gNBs em N2 e N3, UEs por gNB e tabela de sessões (IMSI, IP, DNN, estado, NEA/NIA, AMBR) | APIs internas do AMF e do SMF | [p05_03](../evidencias/screenshots/p05_03_ran.png) |
| **Services** | Cada função com estado, PID, uptime, RAM, reinícios e arranque no boot. Start/Stop/Restart | systemd | [a](../evidencias/screenshots/p05_04_services_a.png), [b](../evidencias/screenshots/p05_04_services_b.webp), [c](../evidencias/screenshots/p05_04_services_c.webp) |
| **Unified Logs** | Logs em direto por função (Live Logs) e eventos classificados (Major Events) | Ficheiros `/var/log/open5gs/*.log` | [antes a](../evidencias/screenshots/p05_05_logs_antes_a.webp), [antes b](../evidencias/screenshots/p05_05_logs_antes_b.webp), [vazio](../evidencias/screenshots/p05_05_logs_vazio.png), [depois a](../evidencias/screenshots/p05_05_logs_depois_a.png), [depois b](../evidencias/screenshots/p05_05_logs_depois_b.webp), [major events a](../evidencias/screenshots/p05_05_major_events_a.png), [major events b](../evidencias/screenshots/p05_05_major_events_b.png) |
| **Metrics** | **Não mostra métricas.** É um editor dos endereços que o Prometheus lê (127.0.0.5:9090, etc.) e regenera o `prometheus.yml` | Configuração do Prometheus | [p05_06](../evidencias/screenshots/p05_06_metrics.png) |
| **Traffic History** | Tráfego ao longo do tempo, por DNN ou por subscritor. Aqui está vazio (ver 5.3) | Prometheus, a partir das métricas do próprio backend do NMS | [p05_07](../evidencias/screenshots/p05_07_traffic_vazio.png) |

### O que se viu nas páginas
- **Alguns cartões do Dashboard só se atualizam com F5.** Aberto antes do passo 8 do setup, o Dashboard mostrava *Subscribers 0*, *5G PLMN 999/70* e *UEs 5G 0/0*. Depois do F5 passou a *1*, *001/01* e *1/1*. Sem recarregar, mostra dados antigos como se fossem atuais, sem aviso.
- **O Dashboard contradiz-se:** o cartão *Config Issues* diz "0, No issues found" e, mais abaixo, a secção *Configuration Validation* mostra um aviso (PLMN do MME 999/70 diferente do 001/01 do AMF).
- **"Active Services 13/32, Some services down"** conta como "em baixo" 19 serviços que não usamos: os 5 de 4G do Open5GS (MME, HSS, PCRF, SGW-C, SGW-U) estão instalados mas desativados, e os de 2G/3G, IMS, SMS e VoWiFi (Osmocom, Kamailio, Asterisk, VectorCore) nem estão instalados. Os 5G estão todos ativos.
- **A RAN Network não mostra o slice** de cada sessão.
- **Services:** a UPF aparece com 0 reinícios, apesar de ter falhado milhares de vezes antes de ser corrigida (3169 erros `tun_open` no `upf.log`, um por arranque falhado). O contador provavelmente recomeçou com o `systemctl reset-failed` da correção; de qualquer forma, o histórico de falhas não aparece no NMS.
- **Unified Logs:** um F5 desmarca os serviços escolhidos e a lista fica vazia.

### As horas do NMS estão 5 horas adiantadas
Na mesma linha de log, o NMS mostra **19:58:26** e o texto do AMF diz `UTC [2026-12-13T14:58:26]`.
O relógio do PC está certo: o evento (reinício do UE) foi às 14:58 em Portugal, e às 16:31 o PC, o UTC e a hora real coincidiam. O NMS mostrava esse evento às 19:58, uma hora que nesse dia ainda não tinha chegado.
```bash
date                                   # PC: 16:31 WET (Europe/Lisbon, sincronizado; no inverno WET = UTC)
docker exec open5gs-nms-backend date   # container do NMS: 11:31 EST (America/New_York)
```

**Porque é que um fuso atrasado (Nova Iorque, UTC−5) põe as horas adiantadas:**
1. O Open5GS escreve nos logs a hora **sem fuso horário**: `14:58:26` (hora de Portugal).
2. O backend do NMS corre com `TZ=America/New_York` (valor por omissão no `docker-compose.yml`) e assume que `14:58` é hora de Nova Iorque.
3. 14:58 em Nova Iorque são 19:58 UTC. O backend converte, convencido de que está a acertar.
4. O browser em Portugal (UTC no inverno) mostra **19:58**.

| | Hora |
|---|---|
| Quando aconteceu (Portugal) | 14:58 |
| O que o NMS pensa que é | 14:58 de Nova Iorque |
| Isso em hora de Portugal | **19:58** (o que aparece no ecrã) |

Com um fuso à frente de Portugal (por exemplo Tóquio) o erro ia no sentido contrário e os eventos apareciam no passado.
A causa de fundo é o Open5GS escrever horas sem fuso nos logs: quem os lê tem de adivinhar o fuso, e o NMS adivinha mal, sem aviso.
Não foi corrigido (seria `TZ=Europe/Lisbon` no `.env` do NMS). Ao comparar com o Wireshark, com o log do UE ou com os logs do sistema, subtrair 5 h.

### Major Events
- **As sessões que falharam aparecem como "PDU session down".** Com a UPF em baixo houve 94 tentativas de sessão (94 `No associated UPF` no `smf.log`), todas recusadas (`No associated UPF` no SMF). O NMS mostra-as como sessões que caíram, mas nunca chegaram a existir. A causa não aparece, e a UPF em baixo nunca aparece como evento.
- **Não há evento "PDU session up"**: só aparecem as sessões a cair, nunca as que sobem.
- Cada tentativa falhada gastou um IP novo (10.45.0.2 até 10.45.0.95).
- **Parar o UE com Ctrl+C não gera nenhum evento nos Major Events.** O core recebe o aviso do gNB (`UEContextReleaseRequest`, *radio-connection-with-ue-lost*, ver 5.5), mas a sessão antiga só é apagada quando o mesmo IMSI volta a registar-se:
  ```
  20:14:01.966  PDU session down  … 10.45.0.4   ← a sessão antiga só é limpa aqui
  20:14:02.184  UE registered                   ← 0,2 s depois, o UE volta
  ```
  Até lá o UE continua a aparecer com sessão (sessão fantasma, em `idle`).
- **Parar o gNB gera logo "Radio disconnected"**, porque a ligação SCTP ao AMF cai. Parar o UE só gera o pedido de release do gNB (o UE passa a `idle`), que os Major Events não classificam, e o UE sai sem *deregistration*.

### UE parado com Ctrl+C: o que fica no core
Parando o UE e depois o gNB (Ctrl+C nos dois), os Live Logs mostram ([screenshot](../evidencias/screenshots/p05_05_logs_ue_gnb_parados.png)):
```
20:44:48.997  [amf] UE Context Release [Action:2]
20:44:48.997  [amf] [Removed] Number of gNB-UEs is now 0
20:44:50.780  [amf] gNB-N2[127.0.0.1] connection refused!!!
20:44:50.780  [amf] [Removed] Number of gNBs is now 0
```
E o Dashboard passa a **UEs 5G 0/1** ([screenshot](../evidencias/screenshots/p05_01_dashboard_ue_parado.png)): 0 ligados, 1 registado.

- A **ligação de rádio** desaparece logo: o gNB deixa de ouvir o UE e pede ao AMF para a libertar (*UE Context Release*).
- O **registo** (AMF) e a **sessão** (SMF e UPF, IP 10.45.0.5) ficam. Não há nenhum `Removed Session`. Só são apagados quando o mesmo IMSI volta a registar-se.

**É o comportamento esperado do 5G, não um erro.** Um UE que desaparece sem avisar pode voltar (falha de cobertura, túnel), por isso a rede não o apaga logo. Usa temporizadores: o UE tem de fazer um registo periódico (T3512, aqui **540 s = 9 min** no `amf.yaml`) e, se não o fizer, a rede faz o *implicit deregistration* (pela norma, T3512 + 4 min ≈ 13 min). Um telemóvel real ao desligar envia *Deregistration Request*; o UERANSIM com Ctrl+C não envia. Não confirmámos se o Open5GS 2.8.0 faz esta limpeza automática: os fantasmas do 5.4 foram limpos à mão ~4 min depois, antes de o tempo acabar.

**Onde o NMS falha:** o Dashboard separa "ligados" de "registados" (0/1) e a página RAN mostra o estado de cada UE (`connected` / `idle`), mas põe os `idle` na tabela "All Active UE Sessions" e conta-os nos UEs da caixa N3 (ver 5.4, os 10 fantasmas). Os Major Events não registam nada quando o UE perde o rádio.

**Como sair de forma limpa** (o UE avisa a rede e a sessão é apagada logo):
```bash
cd ~/UERANSIM && build/nr-cli imsi-001010000000001 -e "deregister normal"
```
**No ponto 7** (10, 50 e 100 UEs), os UEs parados com Ctrl+C acumulam registos e sessões. Reiniciar o AMF, o SMF e a UPF entre patamares (o AMF guarda os registos, o SMF e a UPF as sessões), ou usar o `deregister`.

---

## 5.2 Métricas do Open5GS

Só 4 funções publicam métricas, em `http://<ip>:9090/metrics`: AMF (127.0.0.5), SMF (.4), UPF (.7) e PCF (.13).
O Prometheus do NMS lê-as de 15 em 15 s (`scrape_interval: 15s`) e o Grafana desenha-as.
```bash
for nf in amf:5 smf:4 upf:7 pcf:13; do curl -s http://127.0.0.${nf#*:}:9090/metrics > evidencias/medicoes/p05_metricas_${nf%:*}.txt; done
```
Ficheiros: [AMF](../evidencias/medicoes/p05_metricas_amf.txt), [SMF](../evidencias/medicoes/p05_metricas_smf.txt), [UPF](../evidencias/medicoes/p05_metricas_upf.txt), [PCF](../evidencias/medicoes/p05_metricas_pcf.txt).
Recolhidos com 1 UE ligado, depois de 5 registos e de 94 sessões falhadas (UPF em baixo). O SMF tinha sido reiniciado às 14:57 e o PCF não.

Todas as funções têm também as métricas `process_*` (CPU, RAM, ficheiros abertos, hora de arranque), que servem para o ponto 7.

### AMF (registo)
| Métrica | O que significa | Valor |
|---|---|---|
| `gnb` | gNBs ligados | 1 |
| `ran_ue` | UEs ligados através do gNB | 1 |
| `amf_session` | UEs que o AMF está a acompanhar | 1 |
| `fivegs_amffunction_rm_registeredsubnbr` | UEs registados, por PLMN e slice | 1 (00101, 1-010203) |
| `fivegs_amffunction_rm_reginitreq` / `reginitsucc` | Pedidos de registo inicial / registos com sucesso | 5 / 5 |
| `fivegs_amffunction_amf_authreq` | Pedidos de autenticação enviados | 6 |
| `fivegs_amffunction_amf_authfail` | Falhas de autenticação recebidas, por causa | 1 (causa 21) |
| `fivegs_amffunction_amf_authreject` | Autenticações rejeitadas | 0 |
| `fivegs_amffunction_mm_confupdate` / `confupdatesucc` | *Configuration Update Command* enviados / confirmados | 5 / 0 |
| `fivegs_amffunction_rm_regmob*`, `regperiod*`, `regemerg*` | Registo por mobilidade, periódico e de emergência | 0 (não usados) |
| `fivegs_amffunction_mm_paging5greq` / `paging5gsucc` | Paging | 0 (não usado) |

- 6 autenticações para 5 registos: a causa 21 é *Synch failure* (SQN dessincronizado). É a ressincronização do primeiro arranque do UE: 5 registos + 1 repetição.
- `confupdatesucc` fica a 0. Provavelmente o comando não pede resposta ao UE (não confirmado).

### SMF (sessões)
| Métrica | O que significa | Valor |
|---|---|---|
| `ues_active` | UEs com sessão | 1 |
| `fivegs_smffunction_sm_sessionnbr` | Sessões ativas, por slice | 1 |
| `bearers_active` | Bearers ativos | 1 |
| `pfcp_peers_active` | UPFs associadas (PFCP) | 1 |
| `pfcp_sessions_active` | Sessões PFCP na UPF | 1 |
| `fivegs_smffunction_sm_pdusessioncreationreq` | Sessões pedidas | 4 sem labels + 4 com slice |
| `fivegs_smffunction_sm_pdusessioncreationsucc` | Sessões criadas | **8** |
| `fivegs_smffunction_sm_qos_flow_nbr` | Fluxos de QoS (5QI 9) | **4** |
| `fivegs_smffunction_sm_n4sessionestabreq` | Sessões pedidas à UPF (N4) | **0** |
| `fivegs_smffunction_sm_n4sessionreport` / `reportsucc` | Relatórios N4 | 0 / 0 |
| `gtp1_*`, `gtp2_*`, `gn_rx_*`, `s5c_rx_*`, `gtp_peers_active`, `gtp_new_node_failed` | Papel de GGSN/PGW-C (3G/4G) | 0 (não usados) |

Desde o reinício do SMF houve **4 sessões** (IPs .2, .3, .4 e .5), e a UPF conta 4. Três contadores do SMF não batem certo:
1. Os pedidos são contados duas vezes (uma série com `plmnid=""`, `snssai=""` e outra com o slice). Os sucessos dão 8.
2. `sm_qos_flow_nbr` é 4 com só 1 sessão ativa: sobe a cada sessão e não desce quando são apagadas.
3. `sm_n4sessionestabreq` fica a 0, mas a UPF recebeu 4 pedidos.

### UPF (plano de dados)
| Métrica | O que significa | Valor |
|---|---|---|
| `fivegs_upffunction_upf_sessionnbr` | Sessões ativas | 1 |
| `fivegs_upffunction_upf_qosflows` | Fluxos de QoS, por DNN | 1 (internet) |
| `fivegs_upffunction_sm_n4sessionestabreq` | Sessões pedidas pelo SMF | 4 |
| `fivegs_upffunction_sm_n4sessionreport` / `reportsucc` | Relatórios N4 | 0 / 0 |
| `pfcp_peers_active` | SMFs associados | 1 |
| `fivegs_ep_n3_gtp_indatapktn3upf` / `outdatapktn3upf` | Pacotes GTP-U recebidos / enviados em N3 | **0 / 0** |
| `fivegs_ep_n3_gtp_indatavolumeqosleveln3upf` / `out…` | Volume por nível de QoS em N3 | **sem valor** |

As métricas de tráfego estão sempre a 0 ou vazias (open5gs/open5gs#3100, citado no código do NMS). O Open5GS não tem nenhuma métrica de tráfego que funcione.

### PCF (políticas)
| Métrica | O que significa | Valor |
|---|---|---|
| `fivegs_pcffunction_pa_policyamassoreq` / `succ` | Associações de política de acesso (1 por registo) | 5 / 5 |
| `fivegs_pcffunction_pa_policysmassoreq` / `succ` | Associações de política de sessão (1 por pedido de sessão) | 98 / 98 |
| `fivegs_pcffunction_pa_sessionnbr` | Sessões com política ativa | 1 |

98 = as 94 tentativas falhadas + as 4 sessões que correram bem: o PCF não foi reiniciado e a parte dele correu bem, porque a falha acontecia depois, no SMF.
Só comparando funções se percebe a avaria: o PCF tem 98 políticas de sessão e o SMF só criou 4 sessões. Nenhuma métrica diz "a UPF caiu".

### Métricas declaradas mas sem valor
Aparecem com `# HELP` mas sem número:
- `fivegs_amffunction_rm_regtime` (*Time of registration procedure*): não há métrica de tempo de registo.
- `fivegs_amffunction_rm_reginitfail`, `regmobfail`, `regperiodfail`, `regemergfail`
- `fivegs_smffunction_sm_pdusessioncreationfail` e `sm_n4sessionestabfail`: vazias mesmo depois de 94 sessões falhadas.
- `fivegs_upffunction_sm_n4sessionestabfail`

Consequência: um gráfico do Grafana nunca mostraria a avaria da UPF. As falhas só aparecem nos logs e no Wireshark.

### Notas
- Os contadores voltam a 0 quando a função reinicia. Comparar funções só faz sentido se arrancaram ao mesmo tempo (no ponto 7, reiniciar tudo antes de cada teste).
- O backend do NMS também publica métricas (`127.0.0.1:3001/metrics`). Quase todas são de IMS, OCS e SMS, que aqui não existem.
- No Prometheus (`localhost:9099/targets`) aparecem 3 alvos de 4G em baixo (MME, HSS, PCRF), o que é normal.

---

## 5.3 Tráfego no Grafana e no Traffic History

### Porque está vazio
As métricas de tráfego do Open5GS estão sempre a 0 (5.2). O NMS conta o tráfego de outra forma: lê os contadores da interface da UPF em `/sys/class/net/<dev>/statistics/` e publica-os como `open5gs_gtp_rx_bytes_total{dnn=…}` (e `tx`, e os pacotes).
Mas só lê as sessões do `upf.yaml` que têm `dev:` (`gtp-bandwidth.ts`, `getDnnDevices()`), e o `upf.yaml` do pacote não tem. Resultado: nenhuma série de tráfego, e os painéis ficam vazios.

**Referências (código e documentação originais):**
- NMS, commit `2d4dbeb` (o usado): o filtro `.filter((s: any) => s?.dev)` em [`gtp-bandwidth.ts`, linhas 66-72](https://github.com/paulmataruso/open5gs-nms/blob/2d4dbeb334460d8976a1f25f8b5adde27b4d511c/backend/src/application/use-cases/interface-status/gtp-bandwidth.ts#L66-L72).
- NMS: o *Auto Config* grava as *session pools* com `dev: ''` (vazio) por omissão: [`auto-config.ts`, linhas 236-239](https://github.com/paulmataruso/open5gs-nms/blob/2d4dbeb334460d8976a1f25f8b5adde27b4d511c/backend/src/application/use-cases/auto-config.ts#L236-L239) e [341-342](https://github.com/paulmataruso/open5gs-nms/blob/2d4dbeb334460d8976a1f25f8b5adde27b4d511c/backend/src/application/use-cases/auto-config.ts#L341-L342). Configurar pelo NMS também não resolve, a não ser que se preencha o campo.
- NMS: a documentação do Traffic History ([`docs/features.md`, linhas 2127-2193](https://github.com/paulmataruso/open5gs-nms/blob/2d4dbeb334460d8976a1f25f8b5adde27b4d511c/docs/features.md#L2127-L2193) e [`README.md`, linhas 57-63](https://github.com/paulmataruso/open5gs-nms/blob/2d4dbeb334460d8976a1f25f8b5adde27b4d511c/README.md#L57-L63)) explica o Prometheus e o nftables, mas **não refere** que é preciso o `dev` no `upf.yaml` (verificado a 16/12/2026).
- Open5GS v2.8.0: o `dev` é uma **opção normal e documentada** da UPF (exemplo comentado com `dev: ogstun2` e `dev: ogstun3`), mas a configuração por omissão não o usa: [`configs/open5gs/upf.yaml.in`, linhas 21-25 (por omissão) e 66-88 (exemplo)](https://github.com/open5gs/open5gs/blob/v2.8.0/configs/open5gs/upf.yaml.in#L21-L88).

Ou seja: o campo existe e está documentado no Open5GS; o que falta é a documentação do NMS dizer que depende dele.

### Antes
Tráfego gerado com iperf3 do UE para o PC, pela rede 5G (UE → gNB → GTP-U → UPF → `ogstun` → 10.45.0.1):
```bash
iperf3 -s -B 10.45.0.1                                  # no PC
./scripts/ue.sh iperf3 -c 10.45.0.1 -t 300 -b 20M       # no UE
```
Com 20 Mbit/s a passar na `ogstun`, o Grafana mostra "No data" nos dois painéis de tráfego da UPF, e o Traffic History diz "No data yet".
Mas mostra o UE e a sessão (*UPF Active Sessions 1*): vê a sessão, não vê o que passa nela.
Screenshots: [Grafana UPF](../evidencias/screenshots/p05_08_grafana_upf_antes.png), [Grafana topo](../evidencias/screenshots/p05_08_grafana_topo_antes.png), [Traffic History](../evidencias/screenshots/p05_07_traffic_antes.png).
Números: [p05_trafego_antes.txt](../evidencias/medicoes/p05_trafego_antes.txt) (a `ogstun` contou 58,5 MB, a UPF 0 pacotes, e o NMS não tem séries).
Gerado a 13/12 às 15:52:09, logo a seguir a um iperf3 de 22 s a 20 Mbit/s e **antes** de mudar o `upf.yaml`, com este comando (lê os contadores do kernel da `ogstun` e pergunta ao Prometheus do NMS pelas métricas de tráfego da UPF e do NMS):
```bash
{ echo "# Antes de acrescentar dev: ogstun ao upf.yaml ($(date '+%F %T'))"
  echo "# Logo depois de iperf3 UE->10.45.0.1, 22 s a 20 Mbit/s (53.8 MB)"
  echo "ogstun rx_bytes: $(cat /sys/class/net/ogstun/statistics/rx_bytes)"
  echo "ogstun tx_bytes: $(cat /sys/class/net/ogstun/statistics/tx_bytes)"
  for q in fivegs_ep_n3_gtp_indatapktn3upf fivegs_ep_n3_gtp_outdatapktn3upf open5gs_gtp_rx_bytes_total open5gs_subscriber_up_bytes_total; do
    printf '%s (Prometheus): ' $q
    curl -s "localhost:9099/api/v1/query?query=$q" | python3 -c 'import sys,json;r=json.load(sys.stdin)["data"]["result"];print([x["value"][1] for x in r] if r else "sem séries")'
  done
} > evidencias/medicoes/p05_trafego_antes.txt
```

### A alteração
[configs/open5gs/ponto5/upf.yaml](../configs/open5gs/ponto5/upf.yaml): o original com 2 linhas na sessão IPv4.
```yaml
    - subnet: 10.45.0.0/16
      gateway: 10.45.0.1
      dnn: internet
      dev: ogstun
```
Só na sessão IPv4: as duas sessões usam a mesma `ogstun` e o tráfego seria contado duas vezes.
```bash
sudo cp configs/open5gs/ponto5/upf.yaml /etc/open5gs/upf.yaml && sudo systemctl restart open5gs-upfd
# depois reiniciar o UE (a sessão perde-se com o restart da UPF)
# para desfazer: sudo cp configs/open5gs/original/upf.yaml /etc/open5gs/upf.yaml && sudo systemctl restart open5gs-upfd
```
O NMS não precisa de ser reiniciado: lê o `upf.yaml` a cada recolha.
Depois do restart da UPF, o SMF demorou 17 s a voltar a associar-se (detetou o reinício pelo *Recovery Timestamp* do Heartbeat PFCP: `Remote PFCP restarted` no `smf.log`). O NMS não mostra nada disto.

### Depois
Com o mesmo iperf3, o Grafana mostra o tráfego: *internet Uplink* 2,60 MB/s (= 20,8 Mbit/s, igual ao iperf3) e ~1,9 kpackets/s.
`rate(open5gs_gtp_rx_bytes_total[1m])*8` no Prometheus deu 20,77 Mbit/s.
Screenshots: [Grafana UPF](../evidencias/screenshots/p05_08_grafana_upf_depois.png), [Grafana topo](../evidencias/screenshots/p05_08_grafana_topo_depois.png), [Traffic History](../evidencias/screenshots/p05_07_traffic_depois.png).
O cartão **GTP U-plane traffic** do Dashboard também passou a funcionar: 20,7 Mbps ↑ e 0,2 Mbps ↓ com o iperf3 a 20 Mbit/s ([screenshot](../evidencias/screenshots/p05_01_dashboard_trafego_depois.png)). Antes da alteração mostrava sempre 0,0.

### Notas
- **O painel "UPF N3 Packet Rate" não mede o N3.** Os números vêm da `ogstun`, que está do lado N6 (UPF → rede de dados), não dos túneis GTP-U do N3. O nome engana.
- **O Traffic History não é tempo real.** A resolução mínima é de 5 minutos: o primeiro ponto mostrou 7,40 Mbit/s porque o teste só ocupou parte desse bloco. O teste inteiro (5 min a 20 Mbit/s certos) aparece como uma curva suave com pico de ~17 Mbit/s ([screenshot](../evidencias/screenshots/p05_07_traffic_curva_iperf.png)). Para ver o tráfego ao segundo, só o Grafana.
- **O Grafana precisou de F5** para mostrar as séries novas, apesar de o dashboard ter refresh automático de 15 s.
- Os valores incluem cabeçalhos IP/TCP: a `ogstun` contou 58,5 MB quando o iperf3 enviou 53,8 MB (~9 % a mais).
- **O tráfego por subscritor continua vazio** (`open5gs_subscriber_*`). O NMS cria regras nftables só para os subscritores com **IP fixo** no MongoDB (`session.ue.ipv4`), e só na chain `forward`. O UE aqui recebe o IP do pool, e o tráfego do iperf3 vai para o próprio PC (chain `input`), por isso não seria contado de qualquer forma.
- O cartão "Connected eNodeBs: No data" aparece a vermelho no Grafana, como um alarme, mas é só o 4G que não existe.

---

## 5.4 Tempo até um UE novo aparecer no NMS

### De onde a página RAN tira os UEs
- A página RAN pede `GET /api/interface-status` **de 30 em 30 s** (`RANPage.tsx`, `setInterval(fetchInterfaceStatus, 30000)`). A API precisa de login (sem cookie de sessão responde 401).
- O backend não guarda nada em cache: a cada pedido pergunta ao SMF (`pdu-info`) e ao AMF (`ue-info`, `gnb-info`) (`active-sessions.ts`, `getActive5GUEs()`).
- A API do AMF está aberta em `http://127.0.0.5:9090/ue-info` (sem login) e dá o IMSI, `cm_state`, `mm_state` e o gNB de cada UE.
- Se o SMF e o AMF não devolverem nada, o NMS usa as métricas do Prometheus e mostra UEs sem IMSI nem IP (`metricsOnly`).

Logo, o tempo que se vê no browser = o tempo até o UE aparecer na API + 0 a 30 s até à próxima atualização da página.

### Método
[scripts/medir_aparecer_nms.sh](../scripts/medir_aparecer_nms.sh) arranca um UE de cada vez, cada um com um **IMSI novo** (`nr-ue -i`), para o NMS nunca o ter visto e as sessões fantasma não contarem.
Os IMSIs são os 100 subscritores em massa (001010000000101 a …200, mesma K/OPc do `cm-ue.yaml`), criados com:
```bash
./scripts/subscritores_massa.sh mongosh     # acrescenta uma linha a p03_tempo_subscritores.txt (do colega B): repor com git checkout
```
Em ciclos de ~0,3 s (pedido ao AMF, pedido ao NMS e 0,2 s de pausa) o script pergunta se o IMSI já aparece. Mede, a contar do arranque do `nr-ue`:

| Coluna | O quê |
|---|---|
| `reg` | Registo concluído (log do UE: `Initial Registration is successful`) |
| `pdu` | Sessão PDU estabelecida (log do UE: `PDU Session establishment is successful`) |
| `amf` | O IMSI aparece em `127.0.0.5:9090/ue-info` |
| `nms` | O IMSI aparece em `/api/interface-status` (a API da página RAN) |
| `nms-pdu` | Atraso do NMS depois de a sessão existir |

```bash
./scripts/medir_aparecer_nms.sh          # 10 repetições, IMSIs 101 a 110 (pede a password do sudo e a do NMS)
./scripts/medir_aparecer_nms.sh 10 001010000000111   # outra série, com IMSIs ainda não usados
```
Antes: gNB a correr. O UE 001 pode continuar ligado.
Resultado em `evidencias/medicoes/p05_tempo_aparecer_nms_<data>.txt`.
Cada UE é parado com `kill`, sem *deregistration*: os UEs ficam fantasma no AMF, no SMF e na UPF. Reiniciar o AMF, o SMF e a UPF depois (ver abaixo).

### Resultados
10 repetições, IMSIs 101 a 110 ([p05_tempo_aparecer_nms_20261213_161308.txt](../evidencias/medicoes/p05_tempo_aparecer_nms_20261213_161308.txt)), segundos desde o arranque do `nr-ue`:

| | média | mediana | mín | máx |
|---|---|---|---|---|
| `reg` registo concluído | 0,02 | 0,02 | 0,02 | 0,03 |
| `pdu` sessão PDU | 0,23 | 0,23 | 0,23 | 0,24 |
| `amf` IMSI na API do AMF (só UEs novos, n=10, ver abaixo) | 0,31 | 0,32 | 0,30 | 0,33 |
| `nms` IMSI na API do NMS | 0,39 | 0,38 | 0,37 | 0,41 |
| `nms-pdu` | 0,15 | 0,15 | 0,14 | 0,17 |

Os 10 apareceram todos.

**Atenção às repetições 1 a 5:** uma primeira série foi interrompida ao fim de 5 UEs ([p05_tempo_aparecer_nms_20261213_161247.txt](../evidencias/medicoes/p05_tempo_aparecer_nms_20261213_161247.txt), IMSIs 101 a 105), e a segunda voltou a usar os IMSIs 101 a 105.
Esses 5 ainda estavam no AMF como fantasmas, por isso o ficheiro tem `amf` = 0,01 s nas repetições 1 a 5 (o IMSI já lá estava antes de o UE arrancar; o resumo no fim do ficheiro dá média 0,16 por causa disso).
Na tabela acima, a linha `amf` usa só os UEs realmente novos (os 5 da primeira série e os 106 a 110 da segunda): sempre 0,30 a 0,33 s. As outras colunas são iguais nas duas séries.
Próximas séries: começar num IMSI ainda não usado (`./scripts/medir_aparecer_nms.sh 10 001010000000111`).

- **A API do NMS mostra o UE logo a seguir à sessão PDU** (~0,15 s depois). O script pergunta de ~0,3 em ~0,3 s (pedido ao AMF + pedido ao NMS + 0,2 s de pausa), por isso estes 0,15 s estão no limite da resolução: na prática o backend não acrescenta atraso.
- **A coluna `amf` (0,30 s nos UEs novos) também está no limite da resolução:** o primeiro pedido sai logo no arranque, antes de o UE chegar ao AMF, e o seguinte só ~0,3 s depois.
- **Os ~0,2 s entre `reg` e `pdu`** são iguais em todas as repetições e **não são a sessão PDU**. No arranque das 16:22:04 (logs do UE e do AMF, mesmo relógio):
  ```
  .163  UE   envia Registration Complete e PDU Session Establishment Request
  .368  AMF  "Registration complete" e nsmf_pdusession     ← ~205 ms depois
  .369  SMF  cria o UE e a sessão
  .374  SMF  atribui 10.45.0.2
  .376  UE   PDU Session establishment is successful        ← 8 ms depois do AMF
  ```
  A sessão PDU em si (AMF → SMF → PCF/UDM → UPF → UE) demora ~8 ms. Os ~205 ms passam-se entre o UE enviar as mensagens e o AMF as receber. **O Wireshark (5.5) mostra que ficam paradas no UERANSIM**: o gNB só as envia ao AMF ~200 ms depois de o UE as escrever. Não é tempo do core.
- **O que manda no tempo visto no browser é a página, não o core nem o backend:** a página RAN só pede a API de 30 em 30 s. Um UE novo aparece entre **0,4 s e ~30 s** depois de arrancar (em média ~15 s), conforme o momento do ciclo da página. Com F5 aparece logo.
- No Grafana o atraso é outro: o Prometheus recolhe de 15 em 15 s e o dashboard atualiza de 15 em 15 s, até ~30 s (e na primeira vez foi preciso F5, ver 5.3).

Depois do teste ficaram 10 sessões fantasma no SMF (IMSIs 101 a 110), porque cada UE foi parado com `kill`.

### Os 10 fantasmas no core e no NMS
Estado guardado antes de limpar: [p05_fantasmas_antes_limpar.txt](../evidencias/medicoes/p05_fantasmas_antes_limpar.txt).
Gerado a 13/12 às 16:16:24, depois do `medir_aparecer_nms.sh` e **antes** do reinício do core, com este comando (lê 5 métricas do AMF, do SMF e da UPF e a lista de UEs da API do AMF):
```bash
{ echo "# Sessões fantasma depois de medir_aparecer_nms.sh (15 UEs parados com kill)   $(date '+%F %T')"
  echo "# Só o UE 001 está realmente ligado"
  for x in 5:ran_ue 5:amf_session 4:ues_active 4:pfcp_sessions_active 7:fivegs_upffunction_upf_sessionnbr; do
    printf '%-36s ' "${x#*:}"
    curl -s 127.0.0.${x%%:*}:9090/metrics | grep -E "^${x#*:}[ {]" | awk '{print $NF}'
  done
  echo; echo "# AMF ue-info: supi e cm_state"
  curl -s 127.0.0.5:9090/ue-info | python3 -c 'import sys,json;[print(u["supi"],u["cm_state"],u["mm_state"]) for u in json.load(sys.stdin)["items"]]'
} > evidencias/medicoes/p05_fantasmas_antes_limpar.txt
```

| | Valor | Real |
|---|---|---|
| `ran_ue` (AMF, UEs com contexto no gNB) | 1 | 1 |
| `amf_session`, `ues_active` (SMF), `pfcp_sessions_active`, sessões na UPF | 11 | 1 |
| AMF `ue-info` | 001 `connected`, 101 a 110 `idle registered` | |

- Para o core, os fantasmas são UEs **registados e inativos** (`CM-IDLE`), como um telemóvel com o ecrã desligado. Sem *deregistration*, o core não distingue um UE adormecido de um UE morto. Em princípio desaparecem quando expira o registo periódico (T3512 = 540 s no `amf.yaml`, mais 4 min pela norma), mas não foi confirmado: foram limpos à mão antes.
- Cada fantasma mantém o IP: o UE 001 está em 10.45.0.7 e os fantasmas ocupam 10.45.0.13 a .22.
- **Dashboard:** "UEs 5G 1/11" (1 ativo em 11). Separa os ativos do total ([screenshot](../evidencias/screenshots/p05_09_dashboard_fantasmas.png)). Depois de limpar passa a "1/1". Na mesma caixa, o "Total 1/101" usa como total os **subscritores** (101), não os UEs.
- **RAN Network:** mostra os 11 com o estado (`connected` / `idle`), mas na tabela **"All Active UE Sessions"**: chama "ativas" a sessões de UEs que já não existem. Na caixa **N3** o gNB aparece com 11 UEs, embora um UE `idle` não tenha túnel N3 ativo ([screenshot](../evidencias/screenshots/p05_09_ran_fantasmas.png), [sessões](../evidencias/screenshots/p05_09_ran_fantasmas_sessoes.png)).
- Limpeza: parar o UE e o gNB, `sudo systemctl restart open5gs-amfd open5gs-smfd open5gs-upfd`, voltar a arrancar o gNB e o UE.

---

## 5.5 NMS vs Wireshark

### A captura
O mesmo acontecimento visto nas duas ferramentas: o UE 001 a voltar a registar-se, a sessão PDU e um ping, com a página RAN do NMS aberta.
```bash
./scripts/capturar.sh p05_nms_vs_wireshark     # em lo e ogstun; Ctrl+C no fim
# reiniciar o UE, ./scripts/ue.sh ping -c 5 8.8.8.8, esperar ~40 s
```
[p05_nms_vs_wireshark.pcapng](../evidencias/capturas/p05_nms_vs_wireshark.pcapng): 144 s, 10 005 pacotes na captura original. Também serve o ponto 8 (D).
**A versão no repositório está filtrada** (8780 pacotes), com o filtro do README mais a porta 7557 (GenieACS): o tráfego do browser para o NMS (`localhost:8888`) levava o cookie de sessão e foi retirado.
Por isso os pedidos `/api/interface-status` e `/api/interface-status/gtp-bandwidth` da tabela "O NMS visto no Wireshark" e as contagens de HTTP/1 da tabela de protocolos só se veem nos screenshots e nos números desta secção (tirados da captura original); os pedidos do backend ao AMF e ao SMF (porta 9090) continuam na captura.
No Wireshark: *Analyze → Decode As* com TCP 7777 = HTTP2 para ver o SBI, e *View → Time Display Format → Time of Day*.
Análise feita com `tshark` (os mesmos filtros funcionam no Wireshark):
```bash
tshark -r evidencias/capturas/p05_nms_vs_wireshark.pcapng -d tcp.port==7777,http2 -t ad \
  -Y '(ngap || pfcp || http2.header.name == ":path") && frame.time >= "2026-12-13 16:40:33"'
```

### O registo e a sessão PDU, mensagem a mensagem
Relógio do PC (16:40:33, hora de Portugal). O SCP é o 127.0.0.200: cada pedido SBI aparece duas vezes (para o SCP e do SCP para o destino).

| Hora | De → Para | Mensagem |
|---|---|---|
| .224 | gNB → AMF | NGAP InitialUEMessage, NAS Registration request |
| .225 | AMF → SMF, SMF → UPF | Release da sessão antiga (o fantasma do Ctrl+C), PFCP Session Deletion |
| .226-.227 | → PCF, BSF, UDM, UDR | Apagar política, binding e registos da sessão antiga |
| .229 | AMF → AUSF → UDM → UDR | Pedido de autenticação (vetores 5G-AKA) |
| .231 | AMF ↔ UE | NAS Authentication request / response |
| .232 | AMF → AUSF → UDM → UDR | Confirmação 5G-AKA, auth-events, authentication-status |
| .234 | AMF ↔ UE | NAS Security mode command / complete |
| .234-.238 | AMF → UDM → UDR, AMF → PCF | Registo do AMF no UDM, am-data, smf-select-data, política de acesso |
| .2397 | AMF ↔ gNB | InitialContextSetupRequest / Response (Registration accept) |
| **.4401** | **gNB → AMF** | **UplinkNASTransport ×2: Registration complete + PDU Session Establishment Request** |
| .446 | AMF → SMF | `POST /nsmf-pdusession/v1/sm-contexts` |
| .447-.451 | SMF → UDM/UDR, PCF, BSF | sm-data, subscrição, política de sessão, binding |
| .4528 | SMF ↔ UPF | PFCP Session Establishment Request / Response |
| .4538 | SMF → AMF → gNB | n1-n2-messages, NGAP PDUSessionResourceSetupRequest |
| .4549 | gNB → AMF | PDUSessionResourceSetupResponse |
| .4558 | SMF ↔ UPF | PFCP Session Modification (túnel do gNB) |
| .457 | SMF → UDM → UDR | Registo do SMF |

- **Registo completo em 15 ms** (.224 → .2397), com ~20 pedidos SBI pelo SCP. **Sessão PDU em 16 ms** (.4401 → .457).
- **Os ~200 ms do 5.4 estão no UERANSIM:** o log do UE diz que enviou o Registration Complete e o pedido de sessão às 16:40:33.240, e no fio só aparecem às .4401, vindos do gNB. O AMF responde em 0,2 ms. É um atraso do simulador, não do core: numa medição de registo com o UERANSIM, ~200 ms do total não são da rede 5G.
- **O Ctrl+C no UE não é invisível para o core.** Às 16:40:22,57 o gNB envia `UEContextReleaseRequest [Cause: radio-connection-with-ue-lost]`, o AMF liberta o contexto (`UEContextReleaseCommand`/`Complete`) e o SMF desativa o túnel na UPF (PFCP Session Modification). O UE passa a `CM-IDLE` mas fica registado e com sessão: é assim que nasce um fantasma. Nada disto aparece nos Major Events do NMS.
- **A limpeza do fantasma** (release da sessão antiga, PFCP Session Deletion, ~10 pedidos SBI) vê-se passo a passo no Wireshark. O NMS só mostra um "PDU session down" nos Major Events, no momento em que o UE volta, sem dizer que era uma sessão abandonada.
- Entre as mensagens do UE, o SMF e a UPF trocam **PFCP Heartbeats de ~11 em ~11 s** (é assim que o SMF detetou o reinício da UPF no 5.3).

- O ping: 10 pacotes ICMP em GTP-U na `lo` (N3) e os mesmos em claro na `ogstun` (N6), às 16:40:56.

Screenshots (filtro `ngap || pfcp`): [a](../evidencias/screenshots/p05_11_wireshark_registo_a.png), [b](../evidencias/screenshots/p05_11_wireshark_registo_b.webp). O mesmo UE na página RAN durante a captura: [p05_10](../evidencias/screenshots/p05_10_ran_durante_captura.webp).

### O NMS visto no Wireshark
A mesma captura mostra o NMS a perguntar o estado:

| Hora | Pedido | Quem |
|---|---|---|
| 16:40:26, 16:40:56, 16:41:26 | `GET /api/interface-status` | a página RAN no browser, **de 30 em 30 s** |
| logo a seguir a cada um | `GET 127.0.0.4:9090/pdu-info`, `127.0.0.5:9090/ue-info` | o backend, a responder à página |
| 16:39:44, :47, :50, :53 | `GET /api/interface-status/gtp-bandwidth` | o **Dashboard** (aberto até ~16:39:56), **de 3 em 3 s**: é o cartão *GTP U-plane traffic* |
| 16:40:00, :15, :30, :45, … | `GET ue-info` e `pdu-info` | o backend sozinho, **de 15 em 15 s** (provavelmente a cache de sessões por rádio do Traffic History, `radio-session-cache.ts`; não confirmado) |

- O UE ficou com sessão às 16:40:33,46 e a página só perguntou às **16:40:56**: **~23 s** até aparecer no browser. Confirma o 5.4 (API instantânea, página até 30 s).
- Cada página tem o seu ritmo: Dashboard 3 s (tráfego), RAN 30 s, backend 15 s. Com o Dashboard aberto, o NMS faz ~20 pedidos por minuto só para esse cartão.
- Screenshots (filtro `http.request.uri contains "interface-status" || http.request.uri contains "ue-info"`): [a](../evidencias/screenshots/p05_11_wireshark_nms_polling_a.png), [b](../evidencias/screenshots/p05_11_wireshark_nms_polling_b.webp).
- O NMS não recebe eventos do core: **vai perguntar** (polling). Tudo o que acontece entre duas perguntas, por exemplo um UE que liga e desliga em 10 s, pode nunca aparecer na página.

### Quanto do tráfego é a rede 5G
| Protocolo | Pacotes | De quem |
|---|---|---|
| MongoDB | 2449 (24 %) | core (UDR, PCF), NMS e GenieACS (todos em 127.0.0.1, a captura não os separa). 763 são `hello` (os drivers a verificar o servidor). 32 são consultas do **GenieACS** (TR-069, sem uso aqui): o NMS pergunta-lhe de ~9 em ~9 s (`GET 127.0.0.1:7557/devices`) quantos UEs têm as femtocells, e ele vai ao MongoDB |
| HTTP/1 | 578 | NMS (`ue-info`, `pdu-info`, `gnb-info`, `/api/...`), Prometheus (`/metrics`), healthchecks |
| HTTP/2 (SBI) | 1100 | core: registo, sessão e os PATCH periódicos ao NRF |
| PFCP | 60 | SMF ↔ UPF (inclui os Heartbeats) |
| NGAP | 15 | gNB ↔ AMF |
| GTP-U | 10 | o ping |

O registo e a sessão PDU são ~100 pacotes. A maior parte do que passa na `lo` é gestão e monitorização (NMS, Prometheus, drivers do MongoDB, GenieACS).

### Diferenças
| | NMS | Wireshark |
|---|---|---|
| O que mostra | O **estado**: UE ligado, IP, DNN, AMBR, cifra | As **mensagens** que levaram a esse estado, por ordem |
| Resolução no tempo | Página: 30 s (RAN), 15 s (Grafana), 5 min (Traffic History) | Microssegundos |
| Como obtém os dados | Pergunta ao AMF, SMF e Prometheus de tempos a tempos | Vê tudo o que passa na interface |
| Eventos curtos | Podem passar entre duas perguntas e nunca aparecer | Ficam todos gravados |
| Falhas | Mostra o resultado (sessão "down", UE que não aparece), sem causa | Mostra a mensagem de rejeição e a causa (por exemplo `NETWORK_FAILURE`) e quem a enviou |
| Onde se perde o tempo | Não se vê | Vê-se: os 200 ms no UERANSIM, os 15 ms do registo |
| Plano de dados | Débito agregado (depois do `dev: ogstun`), sem pacotes | Cada pacote GTP-U, com TEID e conteúdo |
| Histórico | Guarda (Prometheus, Traffic History) e fica disponível no browser | Só o que se gravou, e o ficheiro cresce depressa (3,8 MB em 144 s) |
| Quem consegue usar | Qualquer operador, sem saber os protocolos | Exige conhecer NGAP, NAS, PFCP, GTP-U e SBI |
| Limites | O que os endpoints do Open5GS expõem | O que vai em claro: o NAS só é legível porque usamos NEA0 (sem cifra); com NEA1/2 ou SUCI cifrado, o conteúdo esconde-se |

Em resumo: o NMS diz **o que é**, o Wireshark diz **o que aconteceu e porquê**. Para vigiar a rede no dia a dia chega o NMS; para perceber uma falha ou um atraso é preciso o Wireshark (ou os logs).

---

## 5.6 O que o NMS não mostra

Resumo do que foi encontrado nas secções anteriores. Cada linha tem a secção com a evidência.
Os **Live Logs** do NMS têm o texto bruto dos logs do Open5GS, por isso muita coisa da lista está lá escrita, perdida entre centenas de linhas. "Não mostra" quer dizer que o NMS não a apresenta (página, cartão, evento ou métrica): é preciso saber o que procurar nos logs.

### Não mostra
| O quê | Onde se vê em vez disso | Secção |
|---|---|---|
| **A causa de uma falha.** As 94 sessões recusadas (`No associated UPF`, `NETWORK_FAILURE`) aparecem só como "PDU session down"; a UPF em baixo não gera nenhum evento | logs (`smf.log`, `upf.log`), Wireshark | 5.1 Major Events |
| **Sessões a subir.** Não há evento "PDU session up" | logs, Wireshark | 5.1 Major Events |
| **Um UE que perde o rádio.** O `UEContextReleaseRequest (radio-connection-with-ue-lost)` do gNB não gera evento (nos Live Logs aparece como `UE Context Release`) | Wireshark, Live Logs | 5.1, 5.5 |
| **Que uma sessão era fantasma.** A limpeza (release, PFCP Session Deletion) aparece só como "PDU session down" quando o UE volta | Wireshark | 5.1, 5.5 |
| **As mensagens e os tempos dos procedimentos:** registo em 15 ms, sessão PDU em 16 ms, os ~200 ms parados no UERANSIM | Wireshark | 5.4, 5.5 |
| **O estado PFCP entre o SMF e a UPF:** o reinício da UPF e os 17 s sem associação | `smf.log`, Wireshark (Heartbeats) | 5.3 |
| **O histórico de falhas de um serviço:** a UPF falhou 3169 vezes e o Services mostra 0 reinícios | `upf.log`, `journalctl` | 5.1 |
| **O slice de cada sessão** na página RAN. O backend até o recebe (`allowed_slices` no `ue-info` do AMF), mas não o apresenta | AMF `ue-info`, log do AMF (`S_NSSAI[SST:1 SD:0x10203]`), MongoDB | 5.1 |
| **O tráfego, se o `upf.yaml` não tiver `dev:`.** Com a configuração do pacote, Grafana, Traffic History e cartão de tráfego ficam a zero | interface `ogstun` (`ip -s link`) | 5.3 |
| **O tráfego por subscritor**, a não ser para subscritores com IP fixo e tráfego que atravesse o PC (chain `forward`) | Wireshark, nftables à mão | 5.3 |
| **Pacotes GTP-U do N3** (TEID, conteúdo): só débito agregado | Wireshark | 5.3, 5.5 |
| **Falhas e tempo de registo como métricas:** `*fail` e `rm_regtime` existem no Open5GS mas nunca têm valor | logs, Wireshark, `medir_aparecer_nms.sh` | 5.2 |
| **Na página RAN e no Dashboard, eventos mais curtos do que o ciclo da página** (30 s na RAN): um UE que liga e desliga entre dois pedidos. Os Major Events, que leem os logs, apanhá-lo-iam | Wireshark, logs, Major Events | 5.4, 5.5 |
| **Funções fora da lista fixa do NMS:** o SMF2 e a UPF2 do extra | `systemctl` | [guião 3-4, 9.4](guiao_ponto3_4.md) |
| **Se o AMBR é aplicado:** mostra o AMBR configurado (1 Gbps), não o que a UPF faz (não aplica o Session-AMBR) | iperf3, contadores por troço | [guião 3-4, 4.4](guiao_ponto3_4.md) |

### Mostra, mas engana
| O quê | O que realmente se passa | Secção |
|---|---|---|
| **As horas** dos logs e eventos | 5 h adiantadas (backend em `America/New_York`) | 5.1 |
| **Cartões do Dashboard** (subscritores, PLMN, UEs) | Só se atualizam com F5; sem isso mostram dados antigos sem aviso | 5.1 |
| **"Config Issues 0, No issues found"** | Na mesma página há um aviso de validação (PLMN do 4G ≠ 5G) | 5.1 |
| **"Active Services 13/32, Some services down"** | Os 19 "em baixo" são serviços que não usamos (4G desativado, 2G/IMS/SMS nem instalados) | 5.1 |
| **"Total 1/101"** na caixa dos UEs | O total são os subscritores, não UEs | 5.4 |
| **"All Active UE Sessions"** e os UEs na caixa N3 | Incluem os `idle` (fantasmas): 11 "ativos" com 1 UE real | 5.4 |
| **"PDU session down"** nos Major Events | Eram sessões recusadas que nunca subiram | 5.1 |
| **Painel "UPF N3 Packet Rate"** (Grafana) | Mede a `ogstun`, que é o lado N6 | 5.3 |
| **Traffic History** | Média de blocos de 5 min: 7,40 Mbps e uma curva com pico de 17 para um teste a 20 Mbps | 5.3 |
| **"Connected eNodeBs: No data"** a vermelho (Grafana) | Parece um alarme, é o 4G que não existe | 5.3 |
| **Página "Metrics"** | Não mostra métricas, só os endereços que o Prometheus lê | 5.1 |
| **Unified Logs depois de F5** | Perde os serviços escolhidos e mostra a lista vazia | 5.1 |
| **Grafana com séries novas** | Só apareceram depois de F5, apesar do refresh de 15 s | 5.3 |
| **Contadores do SMF** no Grafana | Mostra-os tal como vêm: 8 sessões criadas para 4 reais, 4 QoS flows com 1 sessão | 5.2 |

### Porquê
1. **O NMS pergunta, não é avisado.** Lê o AMF, o SMF e o Prometheus de 3, 15 ou 30 em 30 s. O que acontece entre dois pedidos, ou não fica num endpoint, perde-se.
2. **Só vê o que o Open5GS expõe.** Os endpoints (`ue-info`, `pdu-info`, `gnb-info`, `/metrics`) dão o estado atual, não o histórico nem as causas, e várias métricas do Open5GS estão vazias ou erradas.
3. **Depende de configuração que não documenta:** o `dev:` no `upf.yaml` para o tráfego, IPs fixos para o tráfego por subscritor, o fuso horário no `.env`.
4. **É feito para uma rede completa** (2G a 5G, IMS, SMS, femtocells): conta e desenha o que aqui não existe, e isso esconde o que importa.

Para vigiar o estado da rede o NMS chega. Para perceber **porquê** e **quando** algo aconteceu são precisos os logs e o Wireshark.

---

## 5.7 Falta
- [x] Correr o 5.4 e escrever os resultados.
- [x] NMS vs Wireshark.
- [x] Lista final do que o NMS não mostra.
- [ ] (Opcional) Confirmar se os fantasmas desaparecem sozinhos ao fim de ~13 min (T3512 = 540 s).
