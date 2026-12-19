# Projeto Open5GS NMS

**Comunicações Móveis 2026/27 · Projeto em grupo**

Estamos a avaliar o [open5gs-nms](https://github.com/paulmataruso/open5gs-nms), um sistema de gestão (NMS) para o core 5G Open5GS.
O UERANSIM simula a rede rádio (gNB) e os telemóveis (UEs). No final, vamos compar tudo com o Free5GC usado no guião das aulas.

[Estado e evidências por ponto](#estado)

## Por onde começar
1. Lê o enunciado: [`Projeto_Open5GS_NMS.pdf`](Projeto_Open5GS_NMS.pdf).
2. Instala tudo no teu PC com o [`README_SETUP.md`](README_SETUP.md). Ficas logo com a rede no estado final do ponto 2.
3. Vê abaixo o teu ponto e as [regras](#regras-para-não-nos-atrapalharmos).

| Pasta | Conteúdo |
|---|---|
| [`docs/guiao_ponto1_2.md`](docs/guiao_ponto1_2.md) | Passo a passo dos pontos 1 e 2 e o resultado de cada teste |
| [`docs/guiao_ponto3_4.md`](docs/guiao_ponto3_4.md) | Pontos 3 e 4: subscritores, topologia do guião, AMBR e como testar à mão |
| [`docs/guiao_ponto5.md`](docs/guiao_ponto5.md) | Ponto 5: páginas do NMS, métricas, tráfego no Grafana, tempo até um UE aparecer, NMS vs Wireshark, o que o NMS não mostra |
| [`docs/guiao_ponto6_9.md`](docs/guiao_ponto6_9.md) | Ensaios de falhas, privacidade SUCI e guião da demonstração da Parte D |
| [`docs/guiao_ponto7.md`](docs/guiao_ponto7.md) | Ponto 7: 10, 50 e 100 UEs (registo, CPU e RAM), iperf3 com 1 a 20 UEs, onde está o estrangulamento |
| [`docs/guiao_ponto8.md`](docs/guiao_ponto8.md) | Análise das capturas no Wireshark |
| [`docs/guiao_ponto10.md`](docs/guiao_ponto10.md) | Ponto 10: NMS, WebUI e WebConsole lado a lado; Open5GS e Free5GC (SCP, AMBR, registo) |
| [`docs/fcaps_performance.md`](docs/fcaps_performance.md) | FCAPS, área Performance |
| [`docs/fcaps_security.md`](docs/fcaps_security.md) | FCAPS, área Security: login, limite de tentativas, perfis e container |
| [`docs/fcaps_accounting.md`](docs/fcaps_accounting.md) | FCAPS, área Accounting: cobrança e tráfego por subscritor, medidos |
| [`docs/demonstrador_permanente.md`](docs/demonstrador_permanente.md) | Como montaríamos um demonstrador permanente do NMS (pergunta 4 das orientações) |
| [`scripts/`](scripts/) | Instalação, verificação, capturas e medições (explicados no [setup](README_SETUP.md#no-dia-a-dia)) |
| [`configs/`](configs/) | YAML do core (`original` e `ponto2`) e ficheiros do gNB e do UE |
| [`evidencias/`](evidencias/) | Screenshots, capturas e medições para a apresentação |

## Estado

| Ponto | Tema | Quem | Estado |
|---|---|---|---|
| 1 | Rede base | João Ferreira | Feito |
| 2 | Configurar o core pelo NMS | João Ferreira | Done |
| 3 | Subscritores | Tomás | Feito (NMS, WebUI e script, com tempos) |
| 4 | Topologia do guião | Tomás | Feito, com o Free5GC medido na mesma VM |
| 5 | Monitorização | C (Laredo) | Feito ([guião](docs/guiao_ponto5.md)) |
| 6 | Falhas | Joao Abrunhosa | [Ensaios e estatística das falhas](docs/guiao_ponto6_9.md#repetições-e-tratamento-estatístico) |
| 7 | Desempenho e escala | C (Laredo) | Feito ([guião](docs/guiao_ponto7.md)) |
| 8 | Wireshark | Joao Abrunhosa | [Análise e capturas](docs/guiao_ponto8.md) |
| 9 | Extras (um ou dois) | B (UPF por slice) · Joao Abrunhosa (SUCI) | UPF por slice feita (o NMS não a vê) · [SUCI de perfil A verificado](docs/guiao_ponto6_9.md#resultado-medido) |
| 10 | Comparar ferramentas | C (Laredo) | Feito, com o Free5GC e a WebConsole compilados e medidos no PC do Laredo ([guião](docs/guiao_ponto10.md)) |
| 11 | Avaliação FCAPS | João Ferreira, todos escrevem | As cinco áreas estão preenchidas ([tabela](#ponto-11-avaliação-fcaps)). Falta rever em conjunto |
| 12 | Apresentação | Todos | Ainda falta |

---

## Como funciona a rede

```
  UE ───── gNB ──── N2: NGAP/SCTP ────► AMF ──┐
 (UERANSIM)  │                                │  SBI (HTTP/2, porta 7777), tudo através do SCP
             │                               SMF ─── NRF, AUSF, UDM, UDR, PCF, NSSF, BSF
             │                                │                        │
             │                          N4: PFCP                   MongoDB (subscritores)
             │                                │
             └───── N3: GTP-U ──────────────► UPF ──► ogstun ──► NAT ──► internet

  open5gs-nms (Docker): lê e altera os YAML, reinicia os serviços e mostra estado, logs e métricas
```

**O que acontece quando o UE se liga:**
1. O gNB apresenta-se ao AMF (*NG Setup*). O AMF só aceita se conhecer o PLMN e o TAC.
2. O UE pede o registo. O AMF autentica-o (5G-AKA) com a ajuda do AUSF e do UDM, que usam a K e a OPc do subscritor.
3. O UE pede uma sessão de dados. O SMF escolhe um IP e diz à UPF, por PFCP, como encaminhar o tráfego.
4. Os dados do UE seguem num túnel GTP-U do gNB para a UPF e saem para a internet.

**Têm de bater certo em todo o lado:** PLMN (core, gNB, UE e IMSI), TAC (AMF e gNB), slices (AMF, SMF, gNB, UE e subscritor) e K/OPc (UE e subscritor).
O `./scripts/verificar.sh` confirma o PLMN, o TAC, os slices do AMF, gNB e UE, e se o subscritor existe.

### Endereços
Tudo corre na mesma máquina, cada função com o seu IP de loopback. O PDF diz que o SCP está em 127.0.1.10, mas eu fiz no ip **127.0.0.200**.

| NRF | SCP | AMF | SMF | UPF | AUSF | UDM | PCF | NSSF | BSF | UDR | SEPP |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 127.0.0.10 | 127.0.0.200 | 127.0.0.5 | 127.0.0.4 | 127.0.0.7 | 127.0.0.11 | 127.0.0.12 | 127.0.0.13 | 127.0.0.14 | 127.0.0.15 | 127.0.0.20 | 127.0.1.250 |

Portas: SBI 7777/TCP, NGAP 38412/SCTP, PFCP 8805/UDP, GTP-U 2152/UDP, métricas 9090/TCP (AMF, SMF, UPF e PCF), MongoDB 27017/TCP.
O gNB está em 127.0.0.1 e os UEs recebem IPs de 10.45.0.0/16.

### Configuração atual

| Parâmetro | Valor |
|---|---|
| PLMN / TAC | 001/01 / 1 |
| Slices | 1/010203 e 2/112233 |
| DNN | `internet` |
| UE de teste | IMSI `001010000000001`, slice 1/010203, AMBR 1 Gbps |
| K | `465B5CE8B199B49FAA5F0A2EE238A6BC` |
| OPc | `E8ED289DEBA952E4283B54E88E6183CA` |

A K e a OPc são os valores públicos de exemplo do UERANSIM. É para usá-las em todos os UEs.

---

## O que já foi feito

### Ponto 1: rede base
A rede funciona de ponta a ponta: o gNB liga-se ao AMF, o UE regista-se, recebe um IP e tem internet.

| Evidência | Ficheiro |
|---|---|
| Funções de 5G a verde | [`p01_dashboard.png`](evidencias/screenshots/p01_dashboard.png) |
| gNB ligado e sessão do UE | [`p01_ran_gnb_sessao_ue.png`](evidencias/screenshots/p01_ran_gnb_sessao_ue.png) |
| Ping do UE para a internet | [`p01_ping.png`](evidencias/screenshots/p01_ping.png) |
| NG Setup, registo e sessão PDU | [`p01_registo.pcapng`](evidencias/capturas/p01_registo.pcapng) (os pings desta captura ainda não tinham resposta) |

**Duas adaptações que convém saber explicar:**
- **O UE corre num *network namespace*** (`useNamespace: true`). Como o UE e o core estão na mesma máquina, o kernel via o IP do UE como seu e descartava os pacotes
  (*martian source*). Isolado, o UE comporta-se como uma máquina à parte. Por isso os comandos do UE passam pelo `./scripts/ue.sh`.
- **O `rt_tables` foi copiado para `/etc/iproute2/`**, onde o UERANSIM o procura.

### Ponto 2: configurar o core pelo NMS

| Teste | Resultado | Evidência |
|---|---|---|
| Mudar PLMN, TAC e slices | Funciona. É preciso mudar o PLMN à mão em 4 sítios: GUAMI, TAI e PLMN Support no AMF, e o NRF | [`p02_diff_plmn.txt`](evidencias/medicoes/p02_diff_plmn.txt), [AMF](evidencias/screenshots/p02_amf_plmn_tac_slices.png), [NRF](evidencias/screenshots/p02_nrf_plmn.png), [SMF](evidencias/screenshots/p02_smf_slices.png) |
| O *Validate* apanha um PLMN incoerente? | Não. Com o AMF em 001/01 e o NRF em 999/70, disse que estava tudo válido | Logs do NMS |
| YAML inválido | Bloqueado no browser | [`p02_yaml_invalido.png`](evidencias/screenshots/p02_yaml_invalido.png) |
| AMF num IP que não existe | **Não houve rollback.** O NMS registou sucesso e o AMF ficou em baixo, a reiniciar em ciclo | [`p02_amf_ip_errado.txt`](evidencias/medicoes/p02_amf_ip_errado.txt), [captura](evidencias/capturas/p02_amf_ip_errado.pcapng) |
| gNB com o TAC errado | NG Setup Failure, causa `unknown-PLMN-or-SNPN` | [Wireshark](evidencias/screenshots/p02_ng_setup_failure_wireshark.png), [captura](evidencias/capturas/p02_tac_errado.pcapng) |
| Restaurar um backup | Funciona, e mostra o diff antes | [`p02_diff_restore.png`](evidencias/screenshots/p02_diff_restore.png), [lista](evidencias/screenshots/p02_lista_backups.png) |
| Tempo de corte num Apply | **12,89 ± 0,04 s** sem rede (n = 10, IC 95 %), contra 0,50 ± 0,04 s ao reiniciar só o AMF | [`p02_estatistica_ABC.txt`](evidencias/medicoes/p02_estatistica_ABC.txt) |
| Ordem dos restarts | Todas as funções, por ordem fixa | [`p02_ordem_restarts.txt`](evidencias/medicoes/p02_ordem_restarts.txt) |

**O tempo de corte em detalhe** (17/12/2026). Num Apply, o NMS reinicia todas as funções, mesmo que a alteração só mexa no AMF. Para saber quanto custa essa escolha,
comparámos três formas de reiniciar o core, com 10 repetições cada e um ping do UE de 50 em 50 ms:

| Condição | Corte (média, IC 95 %) | Diferença para o Apply |
|---|---|---|
| **A.** Apply no NMS | [12,89 ± 0,04 s](evidencias/medicoes/p02_corte_A_nms.txt) | – |
| **B.** Reiniciar só o AMF | [0,50 ± 0,04 s](evidencias/medicoes/p02_corte_B_amf.txt) | menos 12,40 ± 0,05 s |
| **C.** A ordem e as pausas do NMS, sem as funções 4G | [6,77 ± 0,05 s](evidencias/medicoes/p02_corte_C_5g.txt) | menos 6,13 ± 0,06 s |

As diferenças são significativas (teste t de Welch, p < 0,001). Pelas horas dos restarts no `journalctl`, o corte divide-se assim (médias):

| Parte do corte | A | B | C |
|---|---|---|---|
| A UPF para → o SMF arranca | 4,22 s | – | 2,15 s |
| O SMF arranca → o AMF arranca | 8,08 s | – | 4,03 s |
| O AMF arranca → o ping volta | 0,57 s | 0,54 s | 0,56 s |

**O que concluímos:**
- **O corte vem das esperas, não do core.** Depois de o AMF arrancar, a rede volta em cerca de 0,55 s nas três condições. O NMS espera um tempo fixo depois de cada
  restart (2 a 5 s), e essas pausas somam 12 s dos 12,89 s.
- **Quase metade do corte não serve para nada numa rede só 5G.** O SGW-U e o SGW-C são funções 4G que não usamos, e reiniciá-las custa 6,13 s.
- **O Apply deve ser feito numa janela de manutenção**, porque corta todos os utilizadores, mesmo que só se mude um nome. Se a alteração só mexer no AMF, reiniciar só essa
  função evita 12,4 s de corte. Se mexer em várias, como o PLMN (AMF e NRF), é preciso reiniciar todas as afetadas.
- **O que melhorávamos no NMS:** reiniciar só as funções cuja configuração mudou, deixar excluir as funções 4G e trocar as pausas fixas por uma verificação de que a função já responde.

**Limitações:** um só PC e um só UE simulado, com as condições medidas em blocos seguidos (A, B, C) e não por ordem aleatória. O gNB e o UE foram religados por um script
([`religar_ran.sh`](scripts/religar_ran.sh)), porque o gNB do UERANSIM não se volta a ligar sozinho. Na B, o corte é quase todo esse religar: só parar o AMF não corta
um UE já ligado (ponto 6).

Antes disto, numa medição única em que religámos o gNB e o UE **à mão**, o corte foi de [39,2 s](evidencias/medicoes/p02_tempo_corte.txt). Noutro Apply, sem intervenção, o gNB ficou 14 minutos desligado.

**Pools de IP e slices.** No Open5GS, um pool de IP liga-se a um **DNN**, nunca a um slice ([screenshot](evidencias/screenshots/p02_smf_pools_por_dnn.png)).
No Free5GC do guião havia um pool por slice. Para ter IPs diferentes por slice é preciso um DNN por slice, ou uma UPF por slice (extra do ponto 9).

---

## O que falta fazer
O PDF tem a lista completa do que mostrar e explicar em cada ponto. Aqui está o resumo e o que já aprendemos que vos pode poupar tempo.
As dicas marcadas com (não testado) são sugestões por confirmar.

### Tomás

#### Ponto 3: subscritores
Passo a passo e resultados em [`docs/guiao_ponto3_4.md`](docs/guiao_ponto3_4.md).

- [x] Criar os três UEs do guião no NMS (menu *Subscribers*), com a K e a OPc acima (por script: `./scripts/subscritores_guiao.sh`):

  | UE | IMSI | Slices | DNN | AMBR (UL/DL) | 5QI |
  |---|---|---|---|---|---|
  | UE11 | 001010000000011 | 1/010203 | internet | 10/20 Mbps | 9 |
  | UE12 | 001010000000012 | 1/010203 e 2/112233 | internet | 100/200 Mbps | 9 |
  | UE21 | 001010000000021 | 1/010203 | internet | 1/2 Mbps | 9 |

- [x] Perceber cada campo: K, OPc, AMF field, SQN, slice por omissão, 5QI e ARP
- [x] Testar o gerador de SIM, a criação em massa e os grupos
- [x] Ver os dados no MongoDB: `mongosh open5gs --eval 'db.subscribers.find()'`
- [x] Medir o tempo para criar 100 subscritores pelo NMS, pela WebUI do Open5GS (porta 9999) e pelo `open5gs-dbctl`:
  `mongosh` 0,61 ± 0,05 s, NMS 0,87 ± 0,46 s (*Import CSV*, os mesmos 100) e 1,19 ± 0,19 s (*SIM Generator*), `open5gs-dbctl` 59,0 ± 1,8 s, WebUI 1,45 ± 0,21 s no servidor e ~15 min com uma pessoa (8,9 ± 1,7 s por subscritor). IC 95 %, pelos registos do NMS, dos scripts e do MongoDB

**O que descobrimos**
- O NMS só aceita o UE-AMBR em Gbps inteiros (mínimo 1 Gbps); o Session-AMBR aceita qualquer unidade. O UE-AMBR em Mbps do guião só por `mongosh` ou `open5gs-dbctl`.
- Os grupos são só do NMS (coleção `nms_subscriber_groups`): o core não os vê. As *Bulk Subscriber Tools* escrevem na ficha do subscritor (IP fixo, MSISDN, sessão nova).
- O *SIM Generator* gera Ki e OPc aleatórios e o slice `sst 1` sem SD: os SIMs gerados não se registam nesta rede (slice 1/010203, K e OPc fixos no UERANSIM).
- A WebUI do Open5GS só cria um subscritor de cada vez (~9 s cada, ~15 min para 100; o servidor só leva ~15 ms por subscritor) e traz o valor por omissão como OP e não OPc, e o slice sem SD.

**Dicas**
- A WebUI do Open5GS **não vem** com o pacote: instala-se à parte, seguindo a documentação do Open5GS.
- O `open5gs-dbctl` está em `misc/db/` no [repositório do Open5GS](https://github.com/open5gs/open5gs).
- Usem IMSIs seguidos para os 100 subscritores, porque o ponto 7 precisa disso. Apaguem-nos entre métodos: a base de dados não impede IMSIs repetidos.

#### Ponto 4: topologia do guião (2 gNBs, 3 UEs, 2 slices)
- [x] Criar os ficheiros dos dois gNBs e dos três UEs (o UE12 precisa de dois, um por slice): `configs/ueransim/p04-*.yaml`
- [x] Pings: UE11 → internet, UE11 → UE12, UE12 → UE21, UE12 a mudar de slice, e entre slices diferentes
- [x] `iperf3` por UE em uplink e downlink: **a UPF respeita o AMBR?** É uma das perguntas em aberto do enunciado
- [x] Tabela: AMBR configurado, medido no Open5GS e medido no Free5GC. Os valores do lab não foram guardados: o Free5GC v4.3.0 foi instalado
  na mesma VM e medido com o mesmo UERANSIM (`scripts/free5gc.sh`, `sudo CORE=free5gc ./scripts/ponto4_testes.sh`)
- [x] Screenshots da página RAN do NMS (`sudo PAUSA=1 ./scripts/ponto4_testes.sh`)

**O que descobrimos** (tudo com `sudo ./scripts/ponto4_testes.sh`)
- **O AMBR é respeitado, mas pelo gNB do UERANSIM e não pela UPF.** No downlink a UPF manda ao gNB o dobro do AMBR e é o gNB que corta (teste 4b do guião).
- O UE12 muda de IP ao mudar de slice, mas fica no mesmo pool (o pool é por DNN). Há conectividade entre slices sem configurar nada: não há isolamento.
- **O SMF envia o limite e a UPF ignora-o, nos dois cores:** nas capturas PFCP, o Create QER leva o MBR igual ao Session-AMBR (UE11: 10000/20000 kbps),
  e mesmo assim a UPF manda ao gNB o dobro do AMBR.
- **A UPF do Free5GC também não aplica o Session-AMBR**: no downlink também manda ao gNB o dobro do AMBR. Nos dois cores quem corta é o gNB.
- No Free5GC os débitos são iguais (teste de Welch: nenhuma diferença significativa) e o UE12 muda de pool (10.60 → 10.61): no Free5GC a pool é por slice.
- **Estatística (secção 4.6 do guião):** 10 repetições por teste e por core com IC 95 %, 100 pings por caminho (~2 ms entre UEs, nos dois cores),
  e um varrimento do AMBR de 1 a 200 Mbps: a UPF deixa passar sempre 2,11 × o AMBR, o UE recebe o AMBR. Tudo medido por scripts (`scripts/estatistica_p04.sh`, `scripts/estatistica.py`), sem cronómetro.
- A página RAN do NMS não mostra o slice de cada sessão.
- Matar um UE com Ctrl+C não o desregista: o core fica com a sessão e o IP ocupados.

**Dicas**
- Com vários UEs: `UE=11 ./scripts/ue.sh ping ...` (o fim do IMSI escolhe o namespace).
- O segundo gNB está em 127.0.0.30 e funciona. O servidor do `iperf3` corre na própria VM com `iperf3 -s -B 10.45.0.1`.

#### Ponto 9 (extra): UPF por slice
- [x] Segunda UPF, com o SMF a escolher pelo slice: `sudo ./scripts/upf_por_slice.sh ligar` (e `desligar`)
- **Antes da demo do NMS: `sudo ./scripts/upf_por_slice.sh desligar`.** Com o extra ligado, o NMS não vê o slice 2.
- [x] Mostrar o tráfego do slice 2 a sair pela outra UPF
- [x] Ver se o NMS mostra o SMF2 e a UPF2: **não**. Nem nas *Services* e na *Topology*, nem a sessão do UE12 no slice 2 na página RAN (as sessões vêm só do SMF original)

O Open5GS só escolhe a UPF por DNN, TAC ou célula, e o guia do NMS só faz UPF por DNN. Para manter o DNN `internet` nos dois slices,
o slice 2 tem o seu próprio SMF (SMF2, que só anuncia o 2/112233 ao NRF) com a sua UPF (UPF2, pool 10.46.0.0/16). Detalhes e resultados no
[guião dos pontos 3 e 4](docs/guiao_ponto3_4.md#ponto-9-extra--uma-upf-por-slice).

### Pessoa C

#### Ponto 5: monitorização
Feito: [docs/guiao_ponto5.md](docs/guiao_ponto5.md).
- [x] Percorrer Dashboard, Services, RAN, Topologia e Logs (*Major Events*), e perceber de onde vem cada dado (5.1)
- [x] Listar as métricas do Open5GS e explicar cada uma: `curl http://127.0.0.5:9090/metrics` (AMF), `.4` (SMF), `.7` (UPF) e `.13` (PCF) (5.2)
- [x] Dashboard do Grafana com UEs ligados e tráfego (5.3: o tráfego só aparece com `dev: ogstun` no `upf.yaml`)
- [x] Medir quanto tempo um UE novo demora a aparecer no NMS (5.4: ~0,4 s na API, até ~30 s na página RAN)
- [x] NMS vs Wireshark (5.5) e o que o NMS não mostra (5.6)

**Dicas**
- Grafana em http://localhost:3000 e Prometheus em http://localhost:9099. No Prometheus, os alvos de 4G aparecem em baixo, o que é normal.
- O dashboard tem uma contradição que vale a pena mostrar: o cartão *Config Issues* diz 0, mas mais abaixo há um aviso de validação ([screenshot](evidencias/screenshots/p01_dashboard.png)).

#### Ponto 7: desempenho e escala
Feito: [docs/guiao_ponto7.md](docs/guiao_ponto7.md) (`scripts/ponto7_patamar.sh` e `scripts/ponto7_iperf.sh`).
- [x] 10, 50 e 100 UEs com `nr-ue -c <ficheiro> -n N` (incrementa o IMSI sozinho): 100/100 com sessão PDU (7.1)
- [x] Em cada patamar: tempo de registo, CPU e RAM do Open5GS, `docker stats` do NMS e se a interface continua rápida (7.1)
- [x] `iperf3` em vários UEs ao mesmo tempo e o ponto em que algo falha: ~0,85 a 1 Gbit/s no total com 1 a 20 UEs, a UPF num core cheio (7.2, 7.3)

**Dicas**
- Precisa dos 100 subscritores do ponto 3 no vosso PC. O IMSI dor ficheiro tem de ser o pimeiro da série.
- Cada UE cria o seu namespace.

#### Ponto 10: comparar ferramentas
Feito: [docs/guiao_ponto10.md](docs/guiao_ponto10.md) (`scripts/p10_free5gc_registo.sh` e `scripts/p10_interfaces.sh`).
- [x] WebConsole do Free5GC, WebUI do Open5GS e open5gs-nms, com os critérios do PDF (10.1 instalação, 10.2 critérios)
- [x] Free5GC e Open5GS: SCP, AMBR e tempos de registo (10.3; o AMBR vem do ponto 4)
- [x] Preencher só com o que verificámos (cada célula diz como foi verificada)

**Dicas**
- O AMBR no Free5GC já está medido (ponto 4). Para ter o Free5GC na vossa VM: instalação e `scripts/free5gc.sh` na secção 4.5 do [guião dos pontos 3 e 4](docs/guiao_ponto3_4.md).
- A WebUI do Open5GS compila-se sem sudo e sem serviço (secção 3.4 do mesmo guião), para a comparar com o NMS e a WebConsole do Free5GC.

### Joao Abrunhosa — Parte D

#### Ponto 6: falhas
Testámos a UPF, o SMF, o AMF, o NRF e o MongoDB. Em cada ensaio, comparámos o estado no NMS com o ping do UE que já estava ligado e a tentativa de registo de um segundo UE. [Guião e resultados](docs/guiao_ponto6_9.md#ponto-6--como-medir-uma-falha).

**Dicas**
- Nesta VM, o systemd está configurado para voltar a arrancar os serviços do Open5GS após 2 s. A falha do NRF por sinal passou entre duas atualizações da página **Services**.
- Nos ensaios do AMF, foi preciso relançar o gNB para repor N2.

#### Ponto 8: Wireshark
- [x] [Ficheiro `hosts`](configs/wireshark/hosts) com os endereços das funções do Open5GS
- [x] [Flow Graph do registo e da sessão PDU](evidencias/screenshots/p08_fluxo_registo_pdu.png)
- [x] PFCP com PDR, FAR e QER, e o encapsulamento GTP-U de um ping com resposta
- [x] Comparar a comunicação pelo SCP (Open5GS) com a direta (Free5GC)
- [x] Tráfego do NMS para o AMF, o SMF e o MongoDB
- [x] [Capturas dos cenários dos pontos 1 a 7](docs/guiao_ponto8.md#cobertura-dos-cenários)

**Dicas**
- Filtros: `ngap`, `nas-5gs`, `pfcp`, `gtp`, `http2`. Se o HTTP/2 não for reconhecido: *Decode As…* → porta 7777 → HTTP2.
- O `p01_registo.pcapng` já dá para o flow graph do registo e da sessão PDU
- Para comparar com o Free5GC (sem SCP): `sudo ./scripts/free5gc.sh ligar` (secção 4.5 do [guião dos pontos 3 e 4](docs/guiao_ponto3_4.md)).
  A UPF do Free5GC envia o GTP-U com origem 127.0.0.1 e não 127.0.0.8: filtrar por porta (`udp.port == 2152`) e não por IP.
- Filtra as capturas antes de as pôr no repositório (ver [regras](#regras-para-não-nos-atrapalharmos))

#### Ponto 9 (extra): SUCI
- [x] Gerar a chave da rede no NMS (*SUCI Keys*, perfil A, X25519)
- [x] Pôr `protectionScheme: 1` e a chave pública no ficheiro local do UE
- [x] [Comparar no Wireshark os Registration Requests](docs/guiao_ponto6_9.md#resultado-medido), com o MSIN legível e protegido

### Todos

#### Ponto 11: avaliação FCAPS
É a avaliação final do NMS: o que faz bem, o que faz mal e o que não faz. Não tem testes novos: junta as conclusões dos outros pontos, e
cada uma precisa de uma prova (screenshot, captura ou medição). O FCAPS é o modelo clássico que divide a gestão de redes em cinco áreas.
Cada pessoa escreve a sua e o João Ferreira junta tudo.

| Área | Pergunta a responder | Quem | Já sabemos | Falta |
|---|---|---|---|---|
| **Fault** | Deteta falhas e avisa? | Joao Abrunhosa | [A API mostrou o estado inativo em 60 ensaios. As atualizações de Services mostraram-no em 49.](docs/guiao_ponto6_9.md#fcaps--fault) | — |
| **Configuration** | É fácil e seguro mudar a configuração? | João Ferreira (core) e Tomás (subscritores) | Dois editores, backups automáticos e restore com diff. Não há validação no Apply, nem diff antes dele, nem rollback se uma função morrer. Cada Apply reinicia tudo, mesmo que só mude um nome, e deixa os utilizadores 12,89 ± 0,04 s sem rede; reiniciar só o AMF dá 0,50 ± 0,04 s, e quase metade do corte (6,13 s) vem de funções 4G que não usamos ([ponto 2](#ponto-2-configurar-o-core-pelo-nms)). O AMBR configurado não é aplicado pela UPF (ponto 4). Subscritores: criar e editar funciona, mas o UE-AMBR só aceita Gbps inteiros (e mostra Mbps gravados por script com a etiqueta Gbps); o *SIM Generator* cria SIMs que não se registam; o Import CSV cria 100 em 0,87 s, mas força o AMBR a 1 Gbps (ponto 3) | — |
| **Accounting** | Sabe quanto gasta cada cliente, para poder cobrar? | Tomás | Em 5G, não. O OCS é só 4G (o Open5GS não tem Nchf). O Traffic History conta bytes por subscritor com `nftables`, mas só para IP fixo e só o tráfego para fora: com IP fixo contou 1 028 000 de 1 028 000 bytes; com IP da pool (o caso normal) e entre UEs contou 0. Detalhe em [docs/fcaps_accounting.md](docs/fcaps_accounting.md) | — |
| **Performance** | Mostra o desempenho da rede? Quanto pesa o NMS? | C (Laredo) Pontos 5 e 7  | Prometheus e Grafana já montados, com contadores do AMF, SMF, UPF e PCF e débito por DNN. Mas: sem alarmes; o tráfego só aparece com o campo opcional `dev: ogstun` no `upf.yaml`, que a configuração de origem não traz e a documentação do NMS não refere; só 4 das 12 funções têm métricas (o SCP, a mais carregada, não); métricas de falhas e de tempo de registo vazias e contadores do SMF errados; atualização de 15 s a 5 min e horas 5 h adiantadas. A interface aguenta 100 UEs (~80 ms). Pesa mais do que o core: ~1,0 a 2,1 GB de RAM (o GenieACS sozinho vai de ~0,66 a 1,7 GB), backend com ~16 % de CPU em média e máximos de ~55 %, 8 GB de disco. O plano de dados fica em ~1 Gbit/s porque a UPF usa um só core. Detalhe em [docs/fcaps_performance.md](docs/fcaps_performance.md) | — |
| **Security** | O acesso e os dados estão protegidos? | João Ferreira | Só em parte. O limite de tentativas funciona na porta 8888 (bloqueia à 11.ª falha, durante 15 min), mas contorna-se pela porta 3001 do backend, aberta à rede (20 tentativas aceites em 20). O login vai em HTTP e a password lê-se no Wireshark. Um *viewer* não altera nada, mas lê a K e a OPc dos subscritores. O container é privilegiado e tem acesso total à máquina. À parte do NMS, a sinalização NAS não vai cifrada: o AMF prefere a NEA0 (cifra nula) na configuração de origem. Detalhe em [docs/fcaps_security.md](docs/fcaps_security.md) | — |

Outras limitações já confirmadas:
- O Apply volta a arrancar as funções de 4G que tínhamos desligado.
- No *Text Editor*, valores com zeros à esquerda têm de ter aspas (`"001"`), senão perdem os zeros.
- A hora no nome dos backups está errada (5 horas a menos), porque o container usa outro fuso horário.

#### Ponto 12: apresentação (15 minutos)

| Parte | Tempo | Quem |
|---|---|---|
| Problema e arquitetura | 2 min | João Ferreira |
| Demo: configuração | 2 min | João Ferreira |
| Demo: subscritores, topologia e slicing | 2 min | Tomás |
| Demo: monitorização e desempenho | 2 min | C |
| Demo: falhas e Wireshark | 2 min | Joao Abrunhosa |
| Comparação e FCAPS | 3 min | C e João Ferreira |
| Conclusões | 2 min | B e Joao Abrunhosa |

- [ ] Temos de decidir sobre um vídeo de reserva demo caso falhe a apresentação
- [ ] Ensaio com perguntas cruzadas: a nota é individual e podem perguntar sobre a parte dos outros (ainda por decidir)
  As alterações no NMS e os testes foram feitos por nós. Cada um acrescenta o que usar

---

## Regras para não nos atrapalharmos
- **Nomes das evidências:** começam pelo número do ponto, por exemplo `p06_falha_upf.pcapng` ou `p03_lista_subscritores.png`.
- **Medições:** guardem a data, o número de UEs e os comandos usados.
- **Depois de cada Apply no NMS:** `sudo ./scripts/setup_ponto1.sh` (para desligar o 4G) e reiniciar o gNB e depois o UE.
- **Não ponham no repositório** o `.env` do NMS nem capturas por filtrar (já está no gitignore). O `capturar.sh` apanha também o vosso browser, incluindo o cookie de login do NMS. Para filtrar:
  ```bash
  cat evidencias/capturas/p06_x.pcapng | tshark -r - -w - -Y 'sctp || pfcp || udp.port==2152 || udp.port==4997 || (icmp && !dns) || tcp.port==7777 || tcp.port==27017 || tcp.port==9090' > /tmp/x.pcapng
  mv /tmp/x.pcapng evidencias/capturas/p06_x.pcapng
  ```
- **Quando acabarem um ponto,** atualizem a tabela [Estado](#estado) e escrevam aqui o que descobriram.
