# Guião dos pontos 3 e 4 (e do extra UPF por slice)

O que foi feito nos pontos 3 (subscritores), 4 (topologia do guião) e no extra do ponto 9 (UPF por slice), como repetir e o resultado de cada teste.
Parte do estado final do ponto 2 ([README_SETUP](../README_SETUP.md), passos 1 a 8). Os comandos `./scripts/...` correm na pasta do projeto.

---

## Ponto 3 — Subscritores

### 3.1 Criar os três UEs do guião
| UE | IMSI | Slices | DNN | AMBR (UL/DL) | 5QI | gNB |
|---|---|---|---|---|---|---|
| UE11 | 001010000000011 | 1/010203 | internet | 10/20 Mbps | 9 | gNB1 |
| UE12 | 001010000000012 | 1/010203 e 2/112233 | internet | 100/200 Mbps | 9 | gNB1 |
| UE21 | 001010000000021 | 1/010203 | internet | 1/2 Mbps | 9 | gNB2 |

K `465B5CE8B199B49FAA5F0A2EE238A6BC` e OPc `E8ED289DEBA952E4283B54E88E6183CA` em todos (como no guião, iguais para todos os UEs).

**Pelo NMS** (é o que se avalia): *Subscribers* → novo subscritor com os valores da tabela. No UE12, acrescentar o segundo slice.
O AMBR aparece em dois sítios: no subscritor (UE-AMBR) e em cada sessão (Session-AMBR). O valor da tabela vai no Session-AMBR.
O UE-AMBR do NMS só aceita Gbps inteiros e fica em 1 Gbps (ver 3.3).
Screenshots: lista de subscritores ([1](../evidencias/screenshots/p03_lista_subscritores1.png), [2](../evidencias/screenshots/p03_lista_subscritores2.png),
[3](../evidencias/screenshots/p03_lista_subscritores3.png), [4](../evidencias/screenshots/p03_lista_subscritores4.png), [5](../evidencias/screenshots/p03_lista_subscritores5.png))
e o UE12 com os dois slices ([1](../evidencias/screenshots/p03_ue12_dois_slices.png), [2](../evidencias/screenshots/p03_ue12_dois_slices1.png)).

**Pelo script** (para pôr a rede no estado certo, ou repor depois de testes):
```bash
./scripts/subscritores_guiao.sh        # cria ou repõe os três (substitui se já existirem)
mongosh --quiet open5gs --eval 'printjson(db.subscribers.findOne({imsi: "001010000000012"}))'
```
Os dados ficam na base `open5gs`, coleção `subscribers`. É daqui que o UDR lê quando o UDM lhe pede os dados do UE.

### 3.2 O que é cada campo
| Campo | Para que serve |
|---|---|
| **K** | Chave secreta de 128 bits, partilhada só pelo SIM e pela rede (UDR). Nunca circula na rede: só se usa para calcular o desafio e a resposta do 5G-AKA. Aqui está **em claro** no MongoDB. |
| **OPc** | Chave do operador, já combinada com a K. O SIM guarda a OPc em vez da OP, para que roubar um SIM não revele a chave de todos. |
| **AMF** (*Authentication Management Field*) | 16 bits que entram no cálculo do vetor de autenticação. O `8000` tem o *separation bit* a 1, obrigatório para os vetores de 4G e 5G. Não confundir com a função AMF. |
| **SQN** | Número de sequência, para o mesmo desafio não poder ser reutilizado (*replay*). Se o SIM e a rede discordam, o UE responde *Synch failure* com o AUTS e o UDM ressincroniza (é o `Authentication failure (Synch failure)` que aparece no primeiro registo). |
| **Slice por omissão** (`default_indicator`) | O slice que o UE recebe se não pedir nenhum. No UE12 é o 1/010203. |
| **5QI** | Classe de QoS normalizada. O 9 é o tráfego "internet" normal: sem débito garantido (*non-GBR*), prioridade 90, atraso até 300 ms. |
| **ARP** | Prioridade de 1 (máxima) a 15 na admissão de sessões, e se a sessão pode tirar recursos a outras (*pre-emption capability*) ou perdê-los (*vulnerability*). Só conta quando a rede está cheia. |
| **UE-AMBR / Session-AMBR** | Débito máximo agregado do UE (todas as sessões non-GBR, aplicado pelo gNB) e de cada sessão PDU (pela norma, aplicado pela UPF; aqui quem o aplica é o gNB, ver 4.4). |

### 3.3 O que o NMS grava (comparado com o script)
Testado a 12/12/2026. Evidências: [`p03_ue11_criado_nms.txt`](../evidencias/medicoes/p03_ue11_criado_nms.txt), [`p03_grupos_mongo.txt`](../evidencias/medicoes/p03_grupos_mongo.txt),
[`p03_bulk_antes.txt`](../evidencias/medicoes/p03_bulk_antes.txt) e [`p03_bulk_depois.txt`](../evidencias/medicoes/p03_bulk_depois.txt).
Screenshots: [UE11 criado no NMS](../evidencias/screenshots/p03_criar_ue11_nms.png) (UE-AMBR em 1 Gbps, Session-AMBR em Mbps), [grupos](../evidencias/screenshots/p03_grupos.png),
*Bulk Add APN* ([1](../evidencias/screenshots/p03_bulk_apn1.png), [2](../evidencias/screenshots/p03_bulk_apn2.png), [resultado](../evidencias/screenshots/p03_bulk_apn_resultado.png)),
*Auto-Assign IPs* ([1](../evidencias/screenshots/p03_bulk_ips1.png), [2](../evidencias/screenshots/p03_bulk_ips2.png), [resultado](../evidencias/screenshots/p03_bulk_ips_resultado.png)) e
*Auto-Assign MSISDN* ([1](../evidencias/screenshots/p03_bulk_msisdn1.png), [2](../evidencias/screenshots/p03_bulk_msisdn2.png), [resultado](../evidencias/screenshots/p03_bulk_msisdn_resultado.png)).

**Criar um UE.** O UE11 foi apagado e criado de novo pelo NMS com os valores da tabela. K, OPc, slice, DNN, 5QI, ARP e Session-AMBR ficam iguais ao que o script grava. A diferença está no UE-AMBR:

| | Script | NMS |
|---|---|---|
| UE-AMBR | 10/20 Mbps (`unit: 2`) | 1 Gbps (`value: 1, unit: 3`) |
| Session-AMBR | 10/20 Mbps | 10/20 Mbps |

- **Porquê:** no formulário do NMS, a secção *UE-AMBR* não tem escolha de unidade. Só aceita Gbps inteiros e troca o 0 por 1, por isso o mínimo é 1 Gbps.
- **Session-AMBR:** dentro de cada slice, esse campo tem escolha de unidade.
- **Como pôr Mbps no UE-AMBR, como no guião:** é preciso o `mongosh` ou o `open5gs-dbctl` (é o que faz o `subscritores_guiao.sh`).
- **Efeito no ponto 4:** nenhum. Com uma só sessão, conta o menor dos dois, que é o Session-AMBR.
- **Cuidado ao editar um UE no NMS:** o UE12 tem o UE-AMBR em 100/200 Mbps (gravado pelo script), mas o formulário mostra "100" e "200" com a etiqueta Gbps
  ([screenshot](../evidencias/screenshots/p03_ue12_dois_slices1.png)). Pelo código, quem mexer no campo grava em Gbps: os 100 Mbps passavam a 100 Gbps.
- **Campos em falta:** o UE acabado de criar não tem `sqn` nem `imeisv`. Só aparecem depois do primeiro registo.

**Grupos.**
- **O que se pode fazer:** criar um grupo (nome e cor), mudar o nome e a cor, e dissolvê-lo. Ao dissolver, os UEs ficam.
- **Onde ficam:** numa coleção à parte, `nms_subscriber_groups`, com o nome, a cor e a lista de IMSIs. A ficha do subscritor não muda, e o core do Open5GS não lê esta coleção.
- **Para que servem:** só para arrumar a lista do NMS. Os membros aparecem juntos e com a cor do grupo, e o grupo pode ser recolhido.
- **O que não fazem:** nenhuma ação se aplica ao grupo inteiro. As *Bulk Subscriber Tools* têm a sua própria seleção de subscritores.

**Bulk Subscriber Tools.** Testadas nos subscritores `...101` a `...105`. Para comparar, usou-se o `...106`, que não foi alterado.

| Ferramenta | Valores | O que ficou nos subscritores |
|---|---|---|
| Auto-Assign IPs | `10.45.1.1` a `10.45.1.5` | `ue.ipv4` na sessão `internet` (a primeira), de `10.45.1.1` a `10.45.1.5`. O SMF passa a dar este IP fixo ao UE, em vez de um da pool. |
| Bulk Add APN | DNN `teste`, slice 1/010203, 10/20 Mbps, 5QI 9 | Uma segunda sessão `teste` no slice 1. A sessão `internet` fica igual. |
| Auto-Assign MSISDN | a começar em `912000101` | `msisdn: ['912000101']` a `['912000105']`, um por subscritor, seguidos |

Ao contrário dos grupos, estas ferramentas escrevem na ficha do subscritor e mudam o que a rede faz.

### 3.4 Criação em massa: tempos
100 subscritores seguidos (`001010000000101` a `...200`, os mesmos do ponto 7), slice 1/010203. Apagar entre métodos:
a base de dados aceita IMSIs repetidos.
```bash
./scripts/subscritores_massa.sh apagar                 # limpa a série
./scripts/subscritores_massa.sh dbctl              # o open5gs-dbctl em ~/open5gs-dbctl (README_SETUP, passo 11)
./scripts/subscritores_massa.sh mongosh
./scripts/subscritores_massa.sh contar                 # confirma que ficaram 100 (usar também depois do NMS e da WebUI)
```

| Método | Tempo para 100: média ± IC 95 % (n) | Porquê |
|---|---|---|
| `mongosh` com um `insertMany` | **0,61 ± 0,05 s** (n = 8) | Uma ligação e uma escrita para os 100 |
| NMS, ***Import CSV*** (os mesmos 100 do script) | **0,87 ± 0,46 s** (n = 3: 0,717 / 1,074 / 0,806), pelos registos do NMS | Um só pedido com o CSV inteiro; o servidor cria um a um: ~9 ms cada |
| NMS, *SIM Generator* com *Auto-provision* | **1,19 ± 0,19 s** (n = 6), pelos registos do NMS | Um pedido à API por subscritor, um a seguir ao outro: ~12 ms cada. **Cria subscritores diferentes** (ver a nota abaixo) |
| `open5gs-dbctl` | **59,0 ± 1,8 s** (n = 4) | Lança um `mongosh` novo por subscritor: cerca de 0,6 s cada, quase tudo arranque do Node.js |
| WebUI do Open5GS, **o servidor** (o pedido do SAVE, enviado por script) | **1,45 ± 0,21 s** (n = 5), por [`scripts/webui_100.py`](../scripts/webui_100.py) | Um pedido por subscritor: ~14,5 ms cada, quase tudo CPU do Node.js (`user`) |
| WebUI do Open5GS, **uma pessoa a usá-la** | **~15 min** (8,9 ± 1,7 s por subscritor, n = 11; para 100: 12 a 18 min), pela hora de gravação no MongoDB | Não há criação em massa: um formulário e um SAVE por subscritor. O servidor leva ~15 ms; o resto é a pessoa |

IC 95 % = média ± t(0,975; n−1)·s/√n, calculado por [`scripts/estatistica.py`](../scripts/estatistica.py) a partir das evidências
(resultado em [`estatistica_resumo.md`](../evidencias/medicoes/estatistica_resumo.md)). O IC do *Import CSV* é largo porque só há 3 corridas.

**Como ler a tabela: o que se compara e com que precisão.**
- **O que cada método cria:**
  - O `open5gs-dbctl`, o `mongosh`, a WebUI e o ***Import CSV*** do NMS criam os 100 subscritores da série, prontos a registar (K e OPc do guião, slice 1/010203, AMBR de 1 Gbps).
    Ficheiro importado: [`p03_nms_import_100.csv`](../evidencias/medicoes/p03_nms_import_100.csv).
  - O ***SIM Generator*** gera K e OPc aleatórios e o slice sem SD (ver mais abaixo). Esses UEs não se registam nesta rede, por isso essa linha mede a rapidez de outra operação.
  - **A comparação justa com os scripts é o *Import CSV*.**
- **O que o *Import CSV* não grava:** cinco campos opcionais que o script grava (estado do subscritor, *barring*, modo de acesso, temporizador RAU/TAU e restrições de acesso).
  O Open5GS trata a sua ausência como 0, que é o valor do script. Não se testou o registo de um UE importado.
  Por isso, a série do ponto 7 voltou a ser criada pelo script.
  - Também se perde o AMBR: a importação põe sempre 1 Gbps.
- **Precisão:**
  - **Scripts:** o `open5gs-dbctl` e o `mongosh` medem-se no próprio script, ao milissegundo.
  - **NMS:** o NMS regista cada subscritor que cria (`docker logs open5gs-nms-backend | grep 'Subscriber created'`), com a hora ao milissegundo.
    A duração vai do primeiro ao último subscritor da rajada. Evidência: [`p03_tempo_nms_registos.txt`](../evidencias/medicoes/p03_tempo_nms_registos.txt).
  - **WebUI:** não regista o que cria. Mede-se pela hora de gravação de cada subscritor no MongoDB (o *timestamp* do `ObjectId`): o intervalo entre dois SAVE seguidos.
    Essa hora só tem resolução de 1 s. Não chega para o NMS (~1 s para 100), mas chega para a WebUI, onde cada subscritor leva ~9 s.
- **Conclusão:** os métodos diferem em **ordens de grandeza**.
  - O `mongosh`, o NMS (*Import CSV* ou *SIM Generator*) e o servidor da WebUI criam 100 subscritores em menos de 1,5 s.
  - O `open5gs-dbctl` leva cerca de um minuto.
  - A WebUI leva minutos **por causa da pessoa**: não tem criação em massa. O servidor dela é tão rápido como o NMS.
- **CPU time do `open5gs-dbctl`** (`time`, 15/12/2026): 100 subscritores levaram 61,5 s reais, com 51,1 s de `user` e 21,9 s de `sys`. Um só subscritor leva ~0,6 s reais e ~0,75 s de CPU.
  O CPU passa o tempo real porque o Node.js arranca com vários *threads*. O `sys` alto vem de criar 100 processos. Escrever no MongoDB leva milissegundos: o custo é lançar o `mongosh` 100 vezes.

**WebUI do Open5GS** (13/12/2026; evidência: [`p03_tempo_webui.txt`](../evidencias/medicoes/p03_tempo_webui.txt);
screenshots: formulário [1](../evidencias/screenshots/p03_webui_formulario1.png) e [2](../evidencias/screenshots/p03_webui_formulario2.png), [lista](../evidencias/screenshots/p03_webui_lista.png)):
- **Instalação:** não vem com o pacote. Foi compilada a do Open5GS 2.8.0, como faz o script oficial (`npm clean-install` e `npm run build` em `webui/`),
  mas em `~/dl` e sem serviço: `HOSTNAME=0.0.0.0 PORT=9999 NODE_ENV=production node server/index.js`. A conta `admin` cria-se com o `docs/assets/webui/mongo-init.js`.
- **Medição:** 3 voltas de 5 subscritores criados à mão, iguais aos da série (IMSI, USIM Type OPc e SD 010203). Na 1.ª volta o `...301` não ficou gravado: nessa volta só há 4.
  O tempo vem da hora de gravação de cada um no MongoDB: 11 intervalos entre dois SAVE seguidos, de 6 a 14 s, com média **8,9 ± 1,7 s** (IC 95 %). Para 100, ~15 min (12 a 18 min).
- **Os 100 pela WebUI, sem a pessoa:** o [`scripts/webui_100.py`](../scripts/webui_100.py) entra na WebUI (CSRF e JWT, como o browser) e envia 100 vezes o `POST /api/db/Subscriber` que o SAVE envia.
  Deu **1,45 ± 0,21 s** (5 corridas, [`p03_tempo_webui_api.txt`](../evidencias/medicoes/p03_tempo_webui_api.txt)). O processo da WebUI gastou ~1,2 s de `user` e ~0,1 s de `sys` (de `/proc/<pid>/stat`).
  Os subscritores ficam iguais aos do script. Corre na VM, contra a WebUI ligada só em `127.0.0.1:9999`.
- **Armadilhas do formulário:** já vem com a K certa, mas o valor `E8ED289D…` está como **OP** e não OPc (é preciso mudar o *USIM Type*). O slice vem sem SD.
  Com os valores por omissão, o UE não se registava nesta rede.
- **Diferenças para o NMS:**
  - **UE-AMBR:** a WebUI deixa escolher a unidade (Kbps, Mbps, Gbps), coisa que o NMS não deixa (3.3).
  - **Lista:** só mostra os IMSIs, sem slice, APN nem IP.
  - **Grupos e ferramentas em massa:** não tem.
- **O *Operator Determined Barring* engana nas duas interfaces.** Tanto a WebUI como o NMS gravam `0`, o mesmo valor do script, e os UEs registam-se.
  Mas a WebUI mostra esse valor como "(0) All Packet Oriented Services Barred", e a ajuda do NMS diz "0=all packet services barred".
  O campo é uma máscara de bits (TS 29.272 7.3.30). "All Packet Oriented Services Barred" é o nome do bit 0, e o valor 0 quer dizer que nenhum bit está ligado: nada fica bloqueado.

Evidência: [`p03_tempo_subscritores.txt`](../evidencias/medicoes/p03_tempo_subscritores.txt). O `open5gs-dbctl` tira-se de `misc/db/` no repositório do Open5GS
(é um script de shell que só chama o `mongosh`; o comando é `add_ue_with_slice imsi k opc dnn sst sd`).

**O que o *SIM Generator* cria** (evidência: [`p03_sim_generator_ue101.txt`](../evidencias/medicoes/p03_sim_generator_ue101.txt) e [screenshot](../evidencias/screenshots/p03_sim_generator.png)):
- **Ki e OPc:** aleatórios e diferentes em cada SIM. O gerador não deixa escolher estes valores.
- **Slice:** `sst: 1` sem SD. O próprio diálogo avisa no *Auto-provision*: "default 'internet' APN (1 Gbps up/down, SST 1, QoS 9)".
- **AMBR:** 1 Gbps, no subscritor e na sessão.

**Porque é que os SIMs gerados não servem nesta rede:**
- A rede só aceita o slice 1/010203, e estes SIMs não têm SD.
- O UERANSIM usa a mesma K e a mesma OPc para todos os UEs, e estes SIMs têm valores aleatórios.

**Para que serve o gerador:** é útil para fazer SIMs reais. Para além do IMSI, gera também o ICCID, o PIN, o PUK e o ADM1. Para encher a base de dados de teste (o ponto 7), o script com o `mongosh` é mais rápido e grava os valores certos.

### 3.5 Como o AUSF e o UDM usam estes dados no registo
1. O UE manda o *Registration Request* com o SUCI (aqui o IMSI vai em claro: `protectionScheme: 0`).
2. O AMF pede a autenticação ao **AUSF**, que a pede ao **UDM**.
3. O UDM obtém o SUPI (o IMSI), pede ao **UDR** a K, a OPc, o AMF e o SQN do subscritor (o UDR lê do MongoDB) e calcula o vetor 5G-AKA: o desafio (RAND), o AUTN e a resposta esperada. Incrementa o SQN e guarda-o.
4. O AMF manda o desafio ao UE. O SIM do UE confirma pelo AUTN que a rede é legítima e responde com o RES\*. O AUSF compara-o com o esperado.
5. Com o UE autenticado, o AMF pede ao UDM os **dados de subscrição**: slices permitidos (o *Allowed NSSAI* depende disto) e o UE-AMBR.
6. Na sessão PDU, o SMF pede ao UDM o DNN, o 5QI, o ARP e o Session-AMBR do slice pedido, e passa as regras à UPF por PFCP.

Um IMSI que não está no MongoDB falha no passo 3. Um slice que não está no subscritor fica fora do *Allowed NSSAI* no passo 5.

---

## Ponto 4 — Topologia do guião (2 gNBs, 3 UEs, 2 slices)

### 4.1 Ficheiros (`configs/ueransim/`)
| Ficheiro | O quê |
|---|---|
| `p04-gnb1.yaml` | gNB1: `nci` 0x10, IPs 127.0.0.1, slices 1/010203 e 2/112233 |
| `p04-gnb2.yaml` | gNB2: `nci` 0x20, IPs **127.0.0.30** (nenhuma função usa este IP) |
| `p04-ue11.yaml` | UE11 → gNB1, slice 1/010203 |
| `p04-ue12-sl1.yaml`, `p04-ue12-sl2.yaml` | UE12 → gNB1, no slice 1 ou no 2. Mesmo IMSI: **corre só um de cada vez** |
| `p04-ue21.yaml` | UE21 → gNB2 (é o `gnbSearchList` que escolhe o gNB) |

Cada UE corre no seu namespace (`useNamespace: true`), com o nome `ueransim-<IMSI>-internet-psi1`. Para correr um comando no UE certo:
`UE=11 ./scripts/ue.sh <comando>` (o `UE` é o fim do IMSI).

### 4.2 Correr tudo de uma vez
```bash
./scripts/subscritores_guiao.sh            # se os subscritores ainda não existirem
sudo ./scripts/ponto4_testes.sh            # cerca de 4 min; PAUSA=1 pára para screenshots do NMS
```
Arranca os 2 gNBs e os 3 UEs, corre os testes abaixo, grava em `evidencias/medicoes/p04_testes_<data>.txt` e desliga tudo no fim.
Também grava o PFCP entre o SMF e a UPF em `evidencias/capturas/p04_pfcp_<data>.pcap`. No fim do resultado, a secção 7 mostra o QER (MBR) que o SMF mandou para cada UE.

### 4.3 Correr à mão (um terminal para cada, sempre os gNBs primeiro)
```bash
cp configs/ueransim/p04-*.yaml ~/UERANSIM/config/
cd ~/UERANSIM && build/nr-gnb -c config/p04-gnb1.yaml            # T1: esperar "NG Setup procedure is successful"
cd ~/UERANSIM && build/nr-gnb -c config/p04-gnb2.yaml            # T2
cd ~/UERANSIM && sudo build/nr-ue -c config/p04-ue11.yaml        # T3: esperar "TUN interface[uesimtun0, 10.45.0.x] is up"
cd ~/UERANSIM && sudo build/nr-ue -c config/p04-ue12-sl1.yaml    # T4
cd ~/UERANSIM && sudo build/nr-ue -c config/p04-ue21.yaml        # T5
```
No T6, na pasta do projeto:
```bash
UE=12 ./scripts/ue.sh ip -4 -br addr show uesimtun0      # IP de cada UE (trocar 12 por 11 ou 21)
UE=11 ./scripts/ue.sh ping -c 3 8.8.8.8                  # UE11 -> internet
sudo tcpdump -nni lo udp port 2152                       # T7: GTP-U entre gNBs e UPF, a correr durante os pings
UE=11 ./scripts/ue.sh ping -c 3 <IP do UE12>             # mesmo gNB
UE=12 ./scripts/ue.sh ping -c 3 <IP do UE21>             # gNBs diferentes
iperf3 -s -B 10.45.0.1                                   # T8: servidor
UE=11 ./scripts/ue.sh iperf3 -c 10.45.0.1 -t 10          # uplink (acrescentar -R para downlink, -u -b 40M para UDP)
```
Mudar o UE12 de slice: Ctrl+C no T4, `sudo build/nr-ue -c config/p04-ue12-sl2.yaml` e ver o IP novo.
Com tudo ligado, o NMS mostra os dois gNBs e os UEs de cada um na página RAN: screenshot.

### 4.4 Resultados
12/12/2026, Open5GS 2.8.0, UERANSIM no commit `4f45e18f` e, a partir de 13/12 às 13:24, no `02672fc8` (ver a nota da versão abaixo). Evidência: [`p04_testes_20261212_185639.txt`](../evidencias/medicoes/p04_testes_20261212_185639.txt).
Repetido a 13/12/2026 com a versão final do script (a que também corre com o Free5GC): os mesmos resultados, em [`p04_testes_20261213_014920.txt`](../evidencias/medicoes/p04_testes_20261213_014920.txt).
Screenshots do NMS: [página RAN com os 2 gNBs e os 3 UEs](../evidencias/screenshots/p04_ran_2gnb_3ue.png) e [Topology](../evidencias/screenshots/p04_topologia.png).
A página RAN não mostra o slice de cada sessão (a *UE Signal* mostra os slices subscritos, não o que está em uso): a mudança de slice do UE12 vê-se pelo IP no ficheiro de resultados.

**Versão do UERANSIM.**
- **A usada nas medições:** o commit `4f45e18f`, de 14/10/2026. O `git describe` mostra `v3.3.0-60` só porque o clone não tem a tag v3.4.0; na verdade, este commit fica 11 commits antes do v3.4.0.
- **A partir de 13/12/2026 (13:24):** as corridas já usaram o `02672fc8` (`v3.4.0-9`), a versão do README_SETUP. Deram os mesmos resultados.
- **A pedida no [`README_SETUP.md`](../README_SETUP.md):** o `02672fc8`, 9 commits depois do v3.4.0.
- **Porque os resultados valem para as duas:** entre os dois commits, a única alteração no código GTP do gNB (`src/gnb/gtp/task.cpp`, 34 linhas) trata pacotes GTP mal formados.
  O `RateLimiter`, que aplica o AMBR no gNB, não mudou. Comparação no GitHub: `aligungr/UERANSIM/compare/4f45e18f...02672fc8`.

| Teste | Resultado |
|---|---|
| NG Setup dos dois gNBs | OK. `nr-cli`: 2 UEs no gNB1 e 1 no gNB2 |
| UE11 → internet | 0 % de perda, cerca de 19 ms |
| UE11 → UE12 (mesmo gNB) | Passa pela UPF: no GTP-U vê-se gNB1 → UPF → gNB1 para cada pacote |
| UE12 → UE21 (gNBs diferentes) | gNB1 → UPF → gNB2, e a resposta gNB2 → UPF → gNB1 |
| UE12 muda do slice 1 para o 2 | O IP muda (10.45.0.7 → 10.45.0.9) mas **fica no mesmo pool** 10.45.0.0/16: no Open5GS o pool é por DNN, não por slice (visto no ponto 2). Prova do slice: [`p04_ue12_slice2_sem_extra.txt`](../evidencias/medicoes/p04_ue12_slice2_sem_extra.txt) (o `/pdu-info` do SMF dá slice 2/112233, 10.45.0.x, a mesma UPF) e [screenshot da página RAN](../evidencias/screenshots/p04_ue12_slice2.png). No Free5GC muda de pool (4.5) |
| UE11 (slice 1) → UE12 (slice 2) | **Há conectividade sem configurar nada**: mesma UPF e mesmo pool. No guião foi preciso acrescentar uma rota na UPF. Não há isolamento entre slices (no Free5GC da VM também não, ver 4.5) |

**AMBR (iperf3 de 10 s, TCP, em Mbps): média ± IC 95 % de 10 repetições em cada core** (secção 4.6):

| UE | AMBR UL/DL | Open5GS UL | Open5GS DL | Free5GC UL | Free5GC DL |
|---|---|---|---|---|---|
| UE11 | 10/20 Mbps | 10,45 ± 0,04 | 20,96 ± 0,08 | 10,44 ± 0,04 | 20,99 ± 0,09 |
| UE12 | 100/200 Mbps | 105,0 ± 0,6 | 211,8 ± 0,3 | 105,0 ± 0,6 | 211,2 ± 0,9 |
| UE21 | 1/2 Mbps | 1,01 ± 0,04 | 2,03 ± 0,04 | 0,97 ± 0,04 | 2,01 ± 0,03 |

**O Open5GS e o Free5GC não diferem:** pelo teste t de Welch, nenhuma das 6 diferenças é significativa (todas com p > 0,19).
Faz sentido: nos dois, quem limita é o mesmo gNB.

As corridas soltas anteriores (5 no Open5GS, 3 no Free5GC, com o `ponto4_testes.sh`) deram os mesmos valores:
- **Open5GS:** [`185639`](../evidencias/medicoes/p04_testes_20261212_185639.txt), [`193544`](../evidencias/medicoes/p04_testes_20261212_193544.txt),
  [`222912`](../evidencias/medicoes/p04_testes_20261212_222912.txt), [`20261213_014920`](../evidencias/medicoes/p04_testes_20261213_014920.txt) e [`20261213_132408`](../evidencias/medicoes/p04_testes_20261213_132408.txt).
- **Free5GC:** [`230518`](../evidencias/medicoes/p04_free5gc_testes_20261212_230518.txt), [`231530`](../evidencias/medicoes/p04_free5gc_testes_20261212_231530.txt)
  e [`20261213_132742`](../evidencias/medicoes/p04_free5gc_testes_20261213_132742.txt).

Free5GC v4.3.0 instalado na mesma VM e medido com o mesmo UERANSIM e o mesmo script (4.5). Os valores do lab das aulas não foram guardados,
e estes são comparáveis: mesma máquina, mesmo gNB e tudo em loopback.

Em UDP a 2× o AMBR recebe-se o AMBR e perde-se 46 % em todos os casos. À primeira vista "o AMBR é respeitado". **Mas quem o aplica não é a UPF.**

**Quem corta o excesso (teste 4b).** O gNB do UERANSIM também aplica o AMBR (`src/gnb/gtp`, classe `RateLimiter`, com os valores que recebe do AMF em NGAP).
Para separar os dois, o script conta os bytes em cada troço com contadores do `iptables` em `lo` (UDP a 2× o AMBR, Mbps):

| UE | Sentido | AMBR | Oferecido | UE → gNB | gNB → UPF | UPF → gNB | gNB → UE | Recebido |
|---|---|---|---|---|---|---|---|---|
| UE11 | UL | 10 | 20 | 21,2 | **11,4** | | | 10,8 |
| UE11 | DL | 20 | 40 | | | **42,1** | 22,9 | 21,5 |
| UE12 | UL | 100 | 200 | 212,2 | 113,5 | | | 108 |
| UE12 | DL | 200 | 400 | | | **421,5** | 228,7 | 216 |
| UE21 | UL | 1 | 2 | 2,1 | 1,1 | | | 1,08 |
| UE21 | DL | 2 | 4 | | | **4,2** | 2,3 | 2,15 |

(Os valores por troço incluem os cabeçalhos GTP-U e RLS, por isso ficam uns 5 % acima.)
Nas 10 repetições de cada core, o troço UPF → gNB no downlink deu **42,14, 421,5 e 4,22 Mbps**, com IC 95 % de ± 0,07 ou menos. É sempre 2,11 × o AMBR: tudo o que é oferecido, mais os cabeçalhos.
O gNB → UPF no uplink deu 11,35, 113,5 e 1,14 Mbps: aí o gNB já cortou.

- **Downlink:** a UPF manda ao gNB o dobro do AMBR, ou seja, tudo. Quem corta é o gNB. **A UPF do Open5GS não aplica o Session-AMBR.**
- **As duas UPFs recebem o limite e ignoram-no.**
  - **O SMF envia o limite.** Ao criar cada sessão, o *PFCP Session Establishment Request* leva um **Create QER** com o MBR igual ao Session-AMBR do subscritor, em kbps.
    Viu-se nos dois cores, nas capturas de 13/12 ([Open5GS](../evidencias/capturas/p04_pfcp_20261213_132408.pcap), [Free5GC](../evidencias/capturas/p04_free5gc_pfcp_20261213_132742.pcap)),
    que estão na secção 7 dos resultados:

    | UE | Session-AMBR | QER do SMF do Open5GS (UL/DL kbps) | QER do SMF do Free5GC (UL/DL kbps) |
    |---|---|---|---|
    | UE11 | 10/20 Mbps | 10000 / 20000 | 10000 / 20000 |
    | UE12, slice 1 | 100/200 Mbps | 100000 / 200000 | 100000 / 200000 |
    | UE21 | 1/2 Mbps | 1000 / 2000 | 1000 / 2000 |
    | UE12, slice 2 | 100/200 Mbps | 100000 / 200000 (do SMF2 para a UPF2) | 100000 / 200000 |

  - **Mesmo assim, as UPFs mandam ao gNB o dobro do AMBR** (teste 4b). Logo, o problema não está no SMF: a UPF recebe o MBR e não o aplica.
    Isto vale para as duas, a do Open5GS e a do Free5GC (`gtp5g`).
  - Para ver noutra captura: `tshark -r <captura> -Y 'pfcp.msg_type == 50' -T fields -e pfcp.ue_ip_addr_ipv4 -e pfcp.ul_mbr -e pfcp.dl_mbr`.
- **Uplink:** o excesso já não chega à UPF, porque o gNB corta antes. Com o UERANSIM não dá para saber se a UPF o aplicaria.
- **Consequência:** o AMBR configurado no NMS só tem efeito se o gNB o aplicar. Com um gNB que não o faça, ou com tráfego vindo da internet, o core não limita.
- **No Free5GC** (4.5) os débitos são os mesmos e o resultado por troço também: a UPF do Free5GC manda ao gNB o dobro do AMBR,
  e é o gNB que corta. **Nenhuma das duas UPFs aplica o Session-AMBR.** O AMBR respeitado no lab das aulas explica-se pelo gNB do UERANSIM.

**Outras observações:**
- Matar um UE (Ctrl+C) não o desregista. O SMF e a UPF ficam com as sessões e os IPs ocupados (`ues_active 3` com `ran_ue 0` no AMF), e cada corrida dá IPs novos (.2, .3, … .9). Interessa ao ponto 6 (o NMS mostra estas sessões fantasma?).
- Os contadores `fivegs_ep_n3_gtp_indatapktn3upf` e `outdatapktn3upf` da UPF ficam a 0 mesmo com tráfego. Interessa ao ponto 5.

### 4.5 Free5GC na mesma VM (para a coluna do Free5GC)
Os débitos do lab das aulas não foram guardados. Em vez de os repetir de memória, o Free5GC foi instalado na VM do projeto e medido
nas mesmas condições do Open5GS: o mesmo UERANSIM, os mesmos ficheiros dos UEs e o mesmo `ponto4_testes.sh`, tudo em loopback.
Os dois cores não correm ao mesmo tempo.

**Instalação** (13/12/2026, em `~/dl`, fora do repositório):
- **Free5GC v4.3.0:** compilado com `make nrf amf smf udr pcf udm nssf ausf upf`. Precisa do Go: instalado o Go 1.27.5 em `~/dl/go`.
- **Webconsole:** só o backend, compilado com `go build`. Serve apenas para criar os subscritores pela API.
- **Módulo `gtp5g`:** a UPF do Free5GC precisa dele. A UPF v4.3.0 **recusa o v0.10.3**, o mais recente (*version mismatch*), por isso ficou o **v0.10.2**.
  O `sudo make install` do `gtp5g` também o põe a carregar no arranque (`/etc/modules-load.d/gtp5g.conf`).
- **Espaço em disco:** ~2 GB.

**Configuração:**
- `configs/free5gc/` é a configuração do Free5GC com três mudanças: PLMN 001/01, o segundo slice como 2/112233 (no original é 1/112233) e AMF em 127.0.0.18.
- Pools: `10.60.0.0/16` no slice 1 e `10.61.0.0/16` no slice 2.
- gNBs: `configs/ueransim/f5gc-gnb1.yaml` e `f5gc-gnb2.yaml`, iguais aos do ponto 4 mas com o AMF do Free5GC. Os UEs usam os mesmos ficheiros.

**Comandos:**
```bash
./scripts/free5gc.sh subscritores                # UE11, UE12 e UE21 na base free5gc (uma vez; mesma K, OPc, slices e AMBR)
sudo ./scripts/free5gc.sh ligar                  # pára o Open5GS e arranca o Free5GC
sudo CORE=free5gc ./scripts/ponto4_testes.sh     # os testes do ponto 4 contra o Free5GC
sudo ./scripts/free5gc.sh desligar               # pára o Free5GC e volta a arrancar o Open5GS
```

**Resultados.** Evidência: [`p04_free5gc_testes_20261212_231530.txt`](../evidencias/medicoes/p04_free5gc_testes_20261212_231530.txt)
e a primeira corrida, [`p04_free5gc_testes_20261212_230518.txt`](../evidencias/medicoes/p04_free5gc_testes_20261212_230518.txt), com o contador "UPF → gNB" ainda errado (ver a nota abaixo).

| Teste | Open5GS | Free5GC |
|---|---|---|
| IPs no slice 1 | 10.45.0.x | 10.60.0.x |
| UE12 muda para o slice 2 | IP novo, mas na mesma pool (10.45.0.x) | **Muda de pool:** 10.60.0.2 → 10.61.0.1. O `smfcfg.yaml` tem uma pool por slice |
| UE11 → UE12, mesmo slice | TTL 64: a UPF passa o pacote de um túnel para o outro | TTL 63: a UPF entrega o pacote ao kernel, que o devolve pela `upfgtp` |
| UE11 (slice 1) → UE12 (slice 2) | Há conectividade | Há conectividade, sem configurar nada: as duas pools estão na mesma UPF |
| Débito TCP (tabela do AMBR) | AMBR respeitado | Igual ao Open5GS |
| UDP a 2× o AMBR | Recebe-se o AMBR, 46 % de perda | Igual |
| Quem corta no uplink | O gNB (no UE11: 21,2 Mbps → 11,4 Mbps) | O gNB (21,2 → 11,3) |
| Quem corta no downlink | O gNB: a UPF manda 2× o AMBR (42,1 Mbps no UE11) | **O gNB: a UPF também manda 2× o AMBR** (42,2 Mbps no UE11, 421,4 no UE12, 4,2 no UE21) |

- **A UPF do Free5GC também não aplica o Session-AMBR**, tal como a do Open5GS. Nos dois cores quem limita é o gNB do UERANSIM.
  Ficou por testar o AMBR por fluxo (*flow rules* com MBR na webconsole): os subscritores só têm o Session-AMBR.
  **O SMF do Free5GC envia o QER com o MBR certo** (captura de 13/12, ver 4.4). Quem não o aplica é a UPF (`gtp5g`), tal como no Open5GS.
- **A suspeita do enunciado** era que a UPF do Open5GS não limitava, "ao contrário do Free5GC no lab". Confirma-se para o Open5GS, mas o Free5GC também não limita.
  O AMBR respeitado no lab explica-se pelo gNB.

- **A UPF do Free5GC envia o GTP-U com origem 127.0.0.1**, que é o IP de saída escolhido pelo kernel, e não com o N3 configurado (127.0.0.8). Vê-se no `tcpdump`.
  Na primeira corrida, o contador "UPF → gNB" do teste 4b procurava a origem 127.0.0.8 e ficou a 0. O script passou a contar pelo destino.
  Isto também interessa ao ponto 8: no Wireshark, um filtro por `ip.src == 127.0.0.8` não apanha o downlink.

### 4.6 Medições repetidas: estatística, latência e varrimento do AMBR
15/12/2026, UERANSIM v3.4.0 (`02672fc8`). Evidências:
- Open5GS: [`p04_estatistica_open5gs_20261215_174724.csv`](../evidencias/medicoes/p04_estatistica_open5gs_20261215_174724.csv) e o [registo](../evidencias/medicoes/p04_estatistica_open5gs_20261215_174724.txt).
- Free5GC: [`p04_estatistica_free5gc_20261215_182044.csv`](../evidencias/medicoes/p04_estatistica_free5gc_20261215_182044.csv) e o [registo](../evidencias/medicoes/p04_estatistica_free5gc_20261215_182044.txt).
- Análise completa: [`estatistica_resumo.md`](../evidencias/medicoes/estatistica_resumo.md).

**Como se mediu** ([`scripts/estatistica_p04.sh`](../scripts/estatistica_p04.sh); análise com [`scripts/estatistica.py`](../scripts/estatistica.py)):
- **Sem cronómetro e sem copiar à mão:** os 2 gNBs e os 3 UEs arrancam uma vez, e o script repete tudo sozinho. Cada valor vai para um CSV com a hora (`date +%s.%3N`).
- **Débito:** 10 repetições, de 10 s cada, por UE e por teste (TCP UL/DL e UDP a 2× o AMBR). Nos testes UDP guardam-se também os contadores por troço do `iptables`, como no 4b.
- **Latência:** 100 pings (`ping -i 0.2`) por caminho. Fica o RTT de cada resposta.
- **Varrimento do AMBR (só no Open5GS):**
  - Para cada valor (1, 5, 10, 20, 50, 100 e 200 Mbps, UL = DL), o script muda o UE-AMBR e o Session-AMBR do UE11 no MongoDB.
  - Depois volta a ligar o UE11, para a sessão nova ler o valor novo, e mede 5 vezes o TCP DL e o UDP DL a 2× o AMBR, com os troços.
  - No fim repõe o UE11 em 10/20 Mbps.
- **Confirmação no PFCP:** o PFCP é capturado durante tudo. No varrimento, o QER que o SMF mandou acompanhou cada valor: MBR de 1000, 5000, 10000, 20000, 50000, 100000 e 200000 kbps.
- **Estatística:** média, desvio-padrão e IC 95 % pela t de Student, e o teste t de Welch entre o Open5GS e o Free5GC.

**Latência** (RTT do ping, ms; média ± IC 95 %, n = 100 por caminho):

| Caminho | Open5GS | Free5GC |
|---|---|---|
| UE11 → UE12 (mesmo gNB) | 2,12 ± 0,12 | 2,06 ± 0,10 |
| UE12 → UE21 (gNBs diferentes) | 2,07 ± 0,11 | 1,99 ± 0,10 |
| UE11 → 8.8.8.8 (internet) | 18,9 ± 0,7 | 19,0 ± 1,2 |

- **Entre UEs, ~2 ms nos dois cores, e os intervalos sobrepõem-se.** Estar no mesmo gNB ou em gNBs diferentes não muda nada: em ambos os casos o pacote vai à UPF e volta, e tudo corre em *loopback* na mesma máquina.
- **Até à internet, ~19 ms:** quase tudo é o caminho fora da VM.
- **Gráfico:** [`p04_latencia.png`](../evidencias/graficos/p04_latencia.png).

**Varrimento do AMBR do UE11 no Open5GS** (Mbps, média ± IC 95 %, n = 5 por valor; em UDP oferece-se 2× o AMBR):

| AMBR | TCP DL | UDP: UPF → gNB | UDP: recebido pelo UE | UPF → gNB ÷ AMBR |
|---|---|---|---|---|
| 1 | 0,94 ± 0,00 | 2,11 ± 0,00 | 0,99 ± 0,01 | 2,11 |
| 5 | 4,82 ± 0,29 | 10,54 ± 0,00 | 4,96 ± 0,04 | 2,11 |
| 10 | 9,63 ± 0,53 | 21,08 ± 0,01 | 9,98 ± 0,02 | 2,11 |
| 20 | 19,54 ± 1,01 | 42,14 ± 0,01 | 19,76 ± 0,11 | 2,11 |
| 50 | 48,48 ± 2,63 | 105,38 ± 0,01 | 49,78 ± 0,44 | 2,11 |
| 100 | 97,70 ± 5,88 | 210,76 ± 0,06 | 98,96 ± 1,18 | 2,11 |
| 200 | 196,6 ± 10,0 | 421,54 ± 0,12 | 197,0 ± 0,0 | 2,11 |

![Varrimento do AMBR](../evidencias/graficos/p04_varrimento_ambr.png)

- **De 1 a 200 Mbps, a UPF deixa passar sempre 2,11 × o AMBR, ou seja, tudo o que é oferecido.** E isto acontece com o QER certo em cada valor.
  O UE recebe sempre o AMBR, porque quem corta é o gNB. É o resultado do 4b, agora em três ordens de grandeza.
- **Uma diferença por explicar:**
  - Nas repetições principais, o UE11 (10/20 Mbps) recebe ~5 % acima do AMBR (20,96 em TCP DL, 21,53 em UDP).
  - No varrimento, com UL = DL, recebe o AMBR ou ligeiramente abaixo (19,54 em TCP, 19,76 em UDP, para 20 Mbps).
  - Deve vir da forma como o limitador do UERANSIM combina o UE-AMBR com o Session-AMBR e o UL com o DL. Não foi investigado.

### 4.7 Para explicar
- **Slicing (S-NSSAI = SST + SD).** O SST é o tipo de serviço (1 eMBB, 2 URLLC, 3 mMTC) e o SD distingue slices do mesmo tipo. O UE pede slices, o AMF só aceita os que estão no subscritor e no `plmn_support`, e o NSSF/NRF escolhem o SMF que serve aquele slice (`smf.info` no `smf.yaml`).
- **Porque é que o tráfego entre UEs passa sempre pela UPF.** O gNB não encaminha IP: para cada sessão só tem um túnel GTP-U até à UPF. A UPF é o ponto de ancoragem que conhece o IP de cada UE. Recebe o pacote no túnel do UE11, vê que o destino é o IP do UE12 e manda-o pelo túnel do UE12, mesmo que os dois estejam no mesmo gNB.
- **TEID.** É o identificador do túnel em cada ponta. O da UPF (uplink) segue para o gNB no *PDU Session Resource Setup*; o do gNB (downlink) segue para a UPF por PFCP. Cada pacote GTP-U leva o TEID de quem o recebe, e é assim que a UPF e o gNB sabem a que sessão (UE) pertence. Vê-se no Wireshark (ponto 8).

### 4.8 Falta (à mão)
- [x] Criar um UE pelo NMS e comparar com o script; grupos e *Bulk Subscriber Tools* (3.3)
- [x] Screenshots da lista de subscritores e do UE12 com os dois slices
- [x] *SIM Generator*: o que gera (K, OPc, slice) e quanto tempo leva para 100 (3.4)
- [x] Tempo de 100 subscritores pela WebUI do Open5GS (porta 9999): ~15 min, pela hora de gravação no MongoDB (3.4)
- [x] Screenshots da página RAN com os 2 gNBs e os 3 UEs (`PAUSA=1`)
- [x] Coluna do Free5GC na tabela do AMBR (Free5GC medido na mesma VM, 4.5)

---

## Ponto 9 (extra) — Uma UPF por slice

### 9.1 Porque é preciso um SMF por slice
O Open5GS **não escolhe a UPF pelo slice**: o SMF só escolhe a UPF por DNN, TAC ou célula (bloco *UPF selection* no
`configs/open5gs/original/smf.yaml`). O guia de UPF remota do NMS (`~/open5gs-nms/docs/remote-upf-guide.md`) também só faz UPF por DNN.
O slice entra uma etapa antes, na escolha do SMF: o AMF pede ao NRF (através do SCP) um SMF para aquele S-NSSAI e DNN, e o NRF devolve o SMF
que anuncia esse slice em `smf.info`. Por isso, para manter o DNN `internet` nos dois slices (como no guião), o slice 2 tem de ter o seu próprio SMF,
e esse SMF a sua UPF.

| Slice | SMF | UPF | Pool | Interface |
|---|---|---|---|---|
| 1/010203 | SMF, 127.0.0.4 (`smf.yaml` sem o slice 2) | UPF, 127.0.0.7 | 10.45.0.0/16 | `ogstun` |
| 2/112233 | **SMF2**, 127.0.0.24 (`smf2.yaml`) | **UPF2**, 127.0.0.27 (`upf2.yaml`) | 10.46.0.0/16 | `ogstun2` |

Os ficheiros estão em `configs/open5gs/ponto9/`. O SMF2 não tem freeDiameter (só serve para o 4G) e funciona.

### 9.2 Ligar e desligar
```bash
sudo ./scripts/upf_por_slice.sh ligar       # guarda a configuração, cria a ogstun2, o NAT e os serviços open5gs-smf2d e open5gs-upf2d
sudo ./scripts/ponto4_testes.sh             # os mesmos testes: o UE12 no slice 2 passa a sair pela UPF2
sudo ./scripts/upf_por_slice.sh desligar    # volta ao smf.yaml do ponto 2 e apaga o SMF2, a UPF2 e a ogstun2
```
Ligar e desligar reinicia o SMF e o AMF: arrancar outra vez os gNBs e os UEs.

**Antes da demo do NMS, desligar o extra** (`sudo ./scripts/upf_por_slice.sh desligar`). Com o extra ligado, há dois problemas:
- **O NMS não vê o slice 2:** o UE12 desaparece da página RAN (9.4).
- **Um *Apply* desliga toda a RAN:** reinicia o AMF e os gNBs do UERANSIM não voltam a ligar-se. Testado com o extra ligado (9.4): o extra sobrevive, mas é preciso voltar a ligar os gNBs e os UEs.

Para mostrar o extra, liga-se de propósito, depois da parte do NMS.

### 9.3 Resultados
12/12/2026. Evidência: [`p09_upf_por_slice.txt`](../evidencias/medicoes/p09_upf_por_slice.txt) e [`p04_testes_20261212_193544.txt`](../evidencias/medicoes/p04_testes_20261212_193544.txt).

| Teste | Sem o extra | Com o extra |
|---|---|---|
| IP do UE12 no slice 2 | 10.45.0.x (mesmo pool) | **10.46.0.2** (pool da UPF2) |
| UE12 (slice 2) → internet | gNB1 → UPF (127.0.0.7) | **gNB1 → UPF2 (127.0.0.27)** |
| UE11 e UE21 (slice 1) | UPF | UPF (não mudam) |
| UE11 (slice 1) → UE12 (slice 2) | gNB1 → UPF → gNB1, TTL 64 | gNB1 → **UPF** → kernel (`ogstun` → `ogstun2`) → **UPF2** → gNB1, TTL 63 |
| Sessões depois dos testes (métricas) | — | SMF: 2 no slice 1; **SMF2: 1 no slice 2**; UPF2: 1 sessão |

- O tráfego de cada slice sai pela sua UPF, com o seu pool. É o que o Free5GC faz com um pool por slice (confirmado no Free5GC da VM, 4.5).
- **Continua a não haver isolamento:** as duas UPFs estão na mesma máquina e o kernel encaminha entre a `ogstun` e a `ogstun2` (o TTL desce 1).
  No guião foi preciso acrescentar uma rota na UPF; aqui é ao contrário: para isolar seria preciso bloquear o encaminhamento entre as duas interfaces.

### 9.4 E o NMS?
O SMF2 e a UPF2 foram configurados fora do NMS, com ficheiros e serviços novos. **O NMS não os vê.**
Evidência: screenshots com o extra ligado e o UE12 no slice 2, e [`p09_servicos_systemd.txt`](../evidencias/medicoes/p09_servicos_systemd.txt), onde o `open5gs-smf2d` e o `open5gs-upf2d` aparecem a correr.

| Página | O que mostra | Porquê (código do NMS) |
|---|---|---|
| *Services* ([1](../evidencias/screenshots/p09_services1.png), [2](../evidencias/screenshots/p09_services2.png), [3](../evidencias/screenshots/p09_services3.png), [4](../evidencias/screenshots/p09_services4.png)) | Só o SMF e a UPF originais | A lista de serviços é fixa (`OPEN5GS_DAEMON_SERVICES`: nrf, amf, smf, upf, …) |
| [*Topology*](../evidencias/screenshots/p09_topologia.png) | Um SMF e uma UPF. Nas sessões só aparecem 10.45.0.5 e 10.45.0.7 | As sessões vêm do SMF original |
| [*RAN*](../evidencias/screenshots/p09_ran_extra_ue12_slice2.png) | **O UE12 desaparece.** O gNB1 diz "2 connected", mas só lista o UE11, e há 2 sessões em vez de 3 | As sessões 5G vêm só do `/pdu-info` do SMF original. A sessão do UE12 está no SMF2 |

- **Consequência:** com uma UPF por slice feita à mão, o NMS deixa de mostrar e de gerir esse slice. As sessões, os serviços e a configuração do SMF2 e da UPF2 ficam fora do NMS.
- **Um *Apply* com o extra ligado** (16/12/2026, evidência: [`p09_apply_com_extra.txt`](../evidencias/medicoes/p09_apply_com_extra.txt)):
  - O `smf.yaml` é reescrito, mas **continua só com o slice 1**: perde só o comentário da 1.ª linha. O `smf2.yaml` e o `upf2.yaml` não são tocados.
  - O SMF2 e a UPF2 **não são reiniciados** (não estão na lista fixa do NMS) e o SMF2 volta a registar-se no NRF reiniciado.
  - O AMF reinicia: **a RAN cai toda** e fica uma sessão órfã do UE12 no SMF2 até ele se voltar a registar. O 4G (MME, SGW-C, SGW-U, HSS, PCRF) volta a arrancar.
  - Depois de voltar a ligar os gNBs e os UEs, o UE12 no slice 2 vai outra vez para o SMF2 e a UPF2 (10.46.0.3).
  - O botão *Apply Changes* só fica ativo depois de uma alteração (`disabled={applying || !dirty}`): para o teste mudou-se o MTU do SMF e repôs-se.
