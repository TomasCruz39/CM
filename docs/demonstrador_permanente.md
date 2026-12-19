# Demonstrador permanente do open5gs-nms

**Pergunta do enunciado:** se fôssemos o fabricante da solução que usámos, como montaríamos nos nossos escritórios um demonstrador permanente,
onde os clientes vêm ver, testar e até ligar os seus próprios telemóveis? Que configuração genérica usar, e com que passos?

**A solução que "vendemos"** é o open5gs-nms: um sistema de gestão para um core 5G Open5GS. O demonstrador tem de mostrar o NMS a gerir
uma rede 5G real, com telemóveis reais, e também a rede simulada que usámos no projeto, para testes repetíveis e com muitos UEs.

Tudo o que aqui se recomenda vem do que medimos no projeto; as secções indicam a evidência. O que **não testámos** (rádio real, SIMs
programáveis, HTTPS) está marcado como tal.

---

## 1. O que o cliente pode fazer no demonstrador

| Cenário | O que vê | Onde está no projeto |
|---|---|---|
| **Ligar o próprio telemóvel** | Recebe um SIM de teste, o telemóvel regista-se, aparece na página RAN do NMS e tem internet | Ponto 1 (com UERANSIM) |
| **Gerir subscritores** | Cria um subscritor no NMS, importa 100 por CSV em menos de 1 s | Ponto 3 |
| **Slices e QoS** | Muda o telemóvel de slice, muda o AMBR e mede o efeito | Ponto 4 |
| **Monitorização** | Dashboard, página RAN, Grafana com o tráfego por DNN | Ponto 5 |
| **Falhas** | Para-se uma função do core e vê-se o que o NMS mostra e quanto tempo a rede fica cortada | Ponto 6 |
| **Escala** | 10, 50 ou 100 UEs simulados a registar-se ao mesmo tempo | Ponto 7 |
| **Comparar configurações** | Corre um script de medição e recebe médias e intervalos de confiança em CSV | Pontos 4, 6 e 7 |

---

## 2. Arquitetura

```
                       Sala de demonstração (caixa blindada para o rádio)
  Telemóveis 5G SA  ~~~~ rádio n78 ~~~~  gNB real (SDR ou small cell)
  dos clientes, com                         │ N2 (NGAP/SCTP) e N3 (GTP-U)
  SIM de teste                              │ VLAN 20 "backhaul"
                                            ▼
  ┌──────────────────────────── Servidor do core (Ubuntu 24.04 LTS) ───────────────────────────┐
  │  Open5GS 2.8.0 (AMF, SMF, UPF, NRF, SCP, AUSF, UDM, UDR, PCF, NSSF, BSF)   MongoDB 8          │
  │  open5gs-nms (Docker) + Prometheus + Grafana                                                │
  │  UERANSIM (2 gNBs e N UEs simulados, para testes repetíveis e de escala)                    │
  │  Servidor iperf3 no lado N6 (ogstun) para as medições                                       │
  └──────────────┬───────────────────────────────────────────────┬──────────────────────────────┘
                 │ VLAN 10 "gestão": só o posto de demonstração   │ N6: NAT para a internet
                 ▼                                                ▼
        Posto de demonstração (ecrã grande,                 Router do escritório
        browser no NMS e no Grafana)
```

**Porque assim:**
- **Um só servidor** para o core, o NMS e o UERANSIM. No projeto tudo correu numa máquina (4 GB de RAM chegam para o core e a rede simulada;
  o NMS sozinho usa 1 a 2,1 GB, ver [FCAPS Performance](fcaps_performance.md)). Para 100 UEs e rádio real, recomenda-se 8 núcleos e 16 GB.
- **Rádio real e rádio simulado lado a lado.** O telemóvel do cliente mostra que funciona "a sério"; o UERANSIM dá testes que se repetem
  sempre iguais, com muitos UEs, e que não dependem do espaço radioelétrico.
- **Uma só SMF e uma só UPF.** O NMS só vê a SMF principal: com uma UPF por slice (o nosso extra), o slice 2 desaparece da página RAN
  ([guião 9.4](guiao_ponto3_4.md#94-e-o-nms)). Num demonstrador do NMS, tudo tem de estar visível no NMS.
- **Rede de gestão separada.** O perfil *viewer* do NMS consegue ler a K e a OPc dos subscritores, o login vai em claro e o container corre
  como root na máquina ([FCAPS Security](fcaps_security.md)). Os visitantes nunca devem ter conta no NMS nem acesso à rede de gestão.

### Material

| Peça | Recomendação | Notas |
|---|---|---|
| Servidor do core | Mini-PC ou servidor x86, 8 núcleos, 16 GB de RAM, 2 portas de rede, SSD de 256 GB | 2 portas: backhaul e N6 |
| gNB real | SDR **USRP B210** com o **srsRAN Project** (gNB em software), ou uma small cell 5G SA comercial | **Não testado por nós.** O NMS tem páginas para small cells comerciais (Radio Provisioning, SAS), também não testadas |
| Caixa blindada | Caixa de Faraday com passa-cabos, onde ficam a antena e os telemóveis durante o teste | Sem licença, não se pode emitir em n78 fora de uma caixa blindada; com licença experimental da ANACOM pode-se cobrir a sala |
| SIMs de teste | SIMs programáveis (por exemplo sysmoISIM-SJA5) e um leitor de smartcards | Programados com o pySim. **Não testado por nós** |
| Telemóveis de reserva | Dois ou três modelos 5G SA com a banda n78, já testados | Para quem não traz telemóvel compatível |
| Posto de demonstração | Ecrã grande e um PC com browser, na VLAN de gestão | |
| Rede | Switch com VLANs | Gestão, backhaul e N6 separados |

---

## 3. Os telemóveis dos clientes

Um telemóvel comercial só se liga à nossa rede se tiver um SIM com as chaves que o core conhece (a K e a OPc). O SIM do operador do cliente
não serve: as chaves dele estão no core do operador.

1. **O cliente recebe um SIM de teste** já gravado com um IMSI da nossa rede (`001 01 …`), uma K e uma OPc **diferentes em cada SIM**.
   No projeto usámos a mesma K e OPc em todos os UEs, mas isso só é aceitável com UEs simulados.
2. **O telemóvel tem de suportar 5G SA (standalone) na banda n78.** Muitos telemóveis só fazem 5G NSA ou precisam que o 5G SA seja ligado
   nas definições. A lista dos modelos testados fica afixada na sala.
3. **A rede usa o PLMN de teste 001/01.** Alguns telemóveis só mostram esta rede com a seleção manual de operador.
4. **Quem não tiver telemóvel compatível** usa um dos telemóveis de reserva, ou vê o mesmo com os UEs do UERANSIM.

Cada SIM fica associado a um subscritor no NMS, com um nome (*nickname*) e um grupo "Visitantes", para se limpar no fim do dia.

---

## 4. Configuração genérica recomendada

Cada linha diz o valor e porquê, a partir do que medimos.

| Parâmetro | Valor | Porquê |
|---|---|---|
| PLMN / TAC | 001/01, TAC 1 | PLMN de teste da norma. Tem de ser igual no AMF, no gNB, no UE e no IMSI ([ponto 2](guiao_ponto1_2.md)) |
| Slices | **1 sem SD** (por omissão, para os telemóveis), **1/010203** e **2/112233** (cenários de slicing) | O *SIM Generator* do NMS cria subscritores com SST 1 sem SD, e com só 1/010203 na rede esses SIMs não se registam ([guião 3.4](guiao_ponto3_4.md#34-criação-em-massa-tempos)) |
| DNN | `internet` | Um só DNN chega: no Open5GS a pool é por DNN, não por slice |
| Pool de IPs | `10.45.0.0/16`, com **IP fixo por subscritor** (ferramenta *Auto-Assign IPs* do NMS) | O Traffic History do NMS só conta o tráfego de subscritores com IP fixo; com IP da pool conta 0 ([FCAPS Accounting](fcaps_accounting.md)) |
| UPF | `dev: ogstun` na sessão do `upf.yaml` ([configs/open5gs/ponto5/upf.yaml](../configs/open5gs/ponto5/upf.yaml)) | Sem isto o NMS e o Grafana não mostram tráfego nenhum ([guião 5.3](guiao_ponto5.md)) |
| SMF e UPF | Uma de cada, a que vem com o Open5GS | O NMS só gere a SMF principal ([guião 9.4](guiao_ponto3_4.md#94-e-o-nms)) |
| AMBR | No **Session-AMBR**, em Mbps; o UE-AMBR fica em 1 Gbps | O formulário do NMS só aceita Gbps inteiros no UE-AMBR ([guião 3.3](guiao_ponto3_4.md)) |
| Limite de débito | Avisar o cliente: a UPF não aplica o AMBR | Medimos que as UPFs do Open5GS e do Free5GC deixam passar o dobro do AMBR; com o UERANSIM quem corta é o gNB simulado ([guião 4.4](guiao_ponto3_4.md#44-resultados)). Com um gNB real, o corte depende desse gNB |
| Cifra (NAS e rádio) | Preferir **NEA2 / NIA2**; deixar NEA0 só para mostrar capturas | A configuração de origem prefere a NEA0 (sem cifra). Com telemóveis de clientes a rede deve cifrar |
| Funções de 4G | Desligadas (`setup_ponto1.sh`) | O NMS volta a ligá-las em cada Apply ([ponto 2](guiao_ponto1_2.md)) |
| Fuso horário do NMS | O mesmo do servidor (`TZ=Europe/Lisbon` no container) | Os containers do NMS correm com 5 h de diferença, e as horas não batem com os logs e as capturas ([FCAPS Performance](fcaps_performance.md)). **Não testado** |
| Acesso ao NMS | HTTPS e `COOKIE_SECURE=true`; só a rede de gestão | O login vai em claro em HTTP ([FCAPS Security](fcaps_security.md)) |

**Configurações alternativas, para comparar** (cada uma é um ficheiro em `configs/` e volta-se à genérica com um script):

| Para comparar | Como |
|---|---|
| Valores de AMBR (1 a 200 Mbps) | `sudo ./scripts/estatistica_p04.sh varrimento` |
| Open5GS contra Free5GC | `sudo ./scripts/free5gc.sh ligar`, depois `sudo CORE=free5gc ./scripts/estatistica_p04.sh` |
| Uma UPF por slice | `sudo ./scripts/upf_por_slice.sh ligar` (e `desligar` no fim) |
| Número de UEs | `ponto7_patamar.sh` e `ponto7_iperf.sh` ([ponto 7](guiao_ponto7.md)) |

---

## 5. Passos de montagem

Os passos 1 a 6 são os do [`README_SETUP.md`](../README_SETUP.md), que testámos do zero; os passos 7 a 10 são o que muda para um demonstrador.

### 5.1 Sistema base
1. Instalar o **Ubuntu Server 24.04 LTS**, com IP fixo em cada porta de rede e NTP ligado (`timedatectl set-ntp true`).
2. Criar as VLANs: 10 (gestão), 20 (backhaul do gNB) e a saída N6 para o router.
3. Instalar os programas base, o **MongoDB 8**, o **Open5GS 2.8.0** (PPA), o **UERANSIM** (commit `02672fc8`) e o **open5gs-nms** (commit `2d4dbeb`):
   [`README_SETUP.md`](../README_SETUP.md), passos 1 a 7. Fixar sempre as versões: o NMS muda quase todos os dias.

### 5.2 Rede e core na configuração genérica
```bash
cd ~/Projeto-CM
sudo ./scripts/setup_ponto1.sh                  # forwarding, NAT de 10.45.0.0/16, 4G desligado, pasta dos backups
sudo ./scripts/aplicar_config_ponto2.sh         # PLMN 001/01, TAC 1, slices 1/010203 e 2/112233 no AMF, NRF e SMF
sudo cp configs/open5gs/ponto5/upf.yaml /etc/open5gs/upf.yaml   # dev: ogstun, para o NMS ver o tráfego
sudo systemctl restart open5gs-upfd
sudo ./scripts/verificar.sh                     # tem de acabar em "Tudo bem"
```
Depois, no NMS (*Configuration*, ou no *Text Editor*), acrescentar o slice SST 1 sem SD ao AMF e ao SMF, e pôr a NEA2 à frente da NEA0 no
`security.ciphering_order` do AMF. **Não testado por nós** (no projeto ficou a configuração do ponto 2).

### 5.3 Abrir o N2 e o N3 ao gNB real
No projeto o gNB era local e o AMF e a UPF escutavam em `127.0.0.5` e `127.0.0.7`. Com um gNB noutro equipamento, têm de escutar no IP
da porta de backhaul (por exemplo `192.168.20.1`):

| Ficheiro | Campo | Valor |
|---|---|---|
| `/etc/open5gs/amf.yaml` | `amf.ngap.server[0].address` | `192.168.20.1` |
| `/etc/open5gs/upf.yaml` | `upf.gtpu.server[0].address` | `192.168.20.1` |

Reiniciar o AMF e a UPF. **Não testado por nós** (usámos sempre loopback).

### 5.4 gNB real (srsRAN Project com USRP B210)
Exemplo de `gnb.yaml`, a ajustar à versão do srsRAN. **Não testado por nós:**
```yaml
cu_cp:
  amf:
    addr: 192.168.20.1          # o AMF, na VLAN de backhaul
    bind_addr: 192.168.20.2     # o gNB
    supported_tracking_areas:
      - tac: 1
        plmn_list:
          - plmn: "00101"
            tai_slice_support_list:
              - sst: 1
              - sst: 1
                sd: 0x010203
              - sst: 2
                sd: 0x112233
ru_sdr:
  device_driver: uhd
  device_args: type=b200
  srate: 23.04
  tx_gain: 50                   # baixo: o rádio fica dentro da caixa blindada
  rx_gain: 40
cell_cfg:
  dl_arfcn: 650000              # n78, 3,75 GHz
  band: 78
  channel_bandwidth_MHz: 20
  common_scs: 30
  plmn: "00101"
  tac: 1
```

### 5.5 SIMs e subscritores
1. **Gerar as chaves:** no NMS, *SIM Generator*, um lote de SIMs (IMSI, K e OPc aleatórios, diferentes em cada SIM) com *Auto-provision*.
   Isto cria logo os subscritores. Guardar o IMSI, a K e a OPc de cada um (estão também na ficha de cada subscritor).
2. **Gravar os SIMs** com o pySim, um por linha da lista (exemplo, **não testado por nós**):
   ```bash
   pySim-prog.py -p 0 -t sysmoISIM-SJA5 -a <ADM1 do cartão> -x 001 -y 01 \
     -i 001010000000201 -s <ICCID> -k <K> -o <OPc>
   ```
3. **Completar os subscritores no NMS:** pôr o IP fixo (*Bulk › Auto-Assign IPs*), o Session-AMBR em Mbps e o grupo "Visitantes".
   O *Import CSV* é o mais rápido (100 subscritores em 0,87 s), mas força o AMBR a 1 Gbps: corrigir depois com as ferramentas *Bulk*
   ([guião 3.4](guiao_ponto3_4.md#34-criação-em-massa-tempos)).
4. **Subscritores dos cenários simulados:** `./scripts/subscritores_guiao.sh` (UE11, UE12 e UE21 com o AMBR do guião).

### 5.6 Monitorização e medição
- **Grafana e Prometheus** já vêm com o NMS. Acrescentar regras de alarme no Prometheus, porque o NMS não traz nenhuma
  ([FCAPS Performance](fcaps_performance.md)): por exemplo, nenhum gNB ligado ao AMF, ou a UPF sem associação PFCP.
- **Medições:** o servidor iperf3 fica na `ogstun` (`iperf3 -s -B 10.45.0.1`). Os scripts `ponto4_testes.sh`, `estatistica_p04.sh` e
  `estatistica.py` medem o débito por segmento, a latência e o PFCP, e dão médias e intervalos de confiança a 95 % em CSV.

### 5.7 Arranque automático e reposição entre visitas
- O core, o MongoDB e o NMS arrancam sozinhos (systemd e Docker). O gNB real também deve arrancar como serviço.
- **Depois de cada Apply no NMS a RAN cai:** o Apply reinicia o AMF, e os gNBs do UERANSIM não voltam a ligar-se sozinhos
  ([guião 9.4](guiao_ponto3_4.md#94-e-o-nms)). No demonstrador corre sempre um vigilante como o `religar_ran.sh`, que volta a arrancar o gNB e os UEs simulados
  quando o AMF reinicia (o nosso trata de um gNB e um UE; para a topologia de 2 gNBs junta-se o que o `demoB.sh` liga). Depois do Apply corre-se também `setup_ponto1.sh`, para voltar a desligar o 4G.
- **Estado de referência:** guardar um backup "demo-base" no NMS (*Backup & Restore*) com a configuração genérica. No fim de cada visita:
  restaurar esse backup, apagar o grupo "Visitantes" e correr `verificar.sh`.

---

## 6. Limitações a avisar o cliente

Medidas no projeto, com a evidência em cada guião.

| Limitação | Evidência |
|---|---|
| A UPF não aplica o AMBR (em 2 cores); quem cortava era o gNB simulado | [Guião 4.4 e 4.6](guiao_ponto3_4.md#44-resultados) |
| Cada Apply reinicia todo o core e corta a rede, mesmo para mudar um nome | [Ponto 2](guiao_ponto1_2.md) |
| O UE-AMBR só aceita Gbps no formulário | [Guião 3.3](guiao_ponto3_4.md) |
| Sem cobrança 5G; contagem por subscritor só com IP fixo | [FCAPS Accounting](fcaps_accounting.md) |
| Sem alarmes; o tráfego só aparece com `dev: ogstun` | [FCAPS Performance](fcaps_performance.md) |
| O *viewer* lê as chaves dos SIMs; login sem HTTPS; container com acesso de root | [FCAPS Security](fcaps_security.md) |
| Com uma UPF por slice, o NMS deixa de ver esse slice | [Guião 9.4](guiao_ponto3_4.md#94-e-o-nms) |
