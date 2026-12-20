# Guião do ponto 10 (comparar ferramentas)

O NMS em contexto: as três ferramentas de gestão e os dois cores, com os mesmos critérios, no mesmo PC.
Cada célula diz **como foi verificada**: medido, visto no código ou usado. Onde vem de um colega, diz-se de quem é a secção.
Ambiente: o do [guião do ponto 5](guiao_ponto5.md) (12 CPUs, 14 GB, Ubuntu 26.04, kernel 7.0).

> **Que UPF em cada teste.** Há duas UPF diferentes neste trabalho, uma de cada core, e não se misturam:
>
> | Teste | Core | UPF usada |
> |---|---|---|
> | Ponto 7 (registo, iperf3 TCP/UDP, ping sob carga) | Open5GS | **UPF do Open5GS** (`open5gs-upfd`, espaço de utilizador), instalada neste PC |
> | Ponto 10, tempos de registo do Free5GC (10.3) | Free5GC | **Nenhuma.** A UPF do Free5GC precisa do módulo de kernel `gtp5g`, que **não foi instalado neste PC** (kernel 7.0; um módulo de kernel com erros pode bloquear a máquina). Só se mede o registo |
> | AMBR e débitos do Free5GC (colega B, [4.4 e 4.5](guiao_ponto3_4.md)) | Free5GC | **UPF do Free5GC** com `gtp5g` v0.10.2, numa VM |
>
> Quando este guião diz "sem UPF", quer dizer **sem a UPF do Free5GC**. A UPF do Open5GS está sempre instalada e é a que carrega todo o tráfego do ponto 7.

---

## 10.1 Instalação (15/12/2026, no PC do Laredo)

Tudo em `~/dl`, fora do repositório, sem sudo (Node e Go por tarball). Os tempos são do relógio, com a rede de casa.

| | open5gs-nms | WebUI do Open5GS | WebConsole do Free5GC |
|---|---|---|---|
| Versão | commit 2d4dbeb | v2.8.0 (`webui/` do repositório do Open5GS) | v4.3.0 (submódulo `webconsole` do Free5GC) |
| Vem com o core? | Não: projeto à parte | **Não vem no pacote** do Open5GS: compila-se a partir do código | Vem no repositório do Free5GC, compila-se com o resto |
| Precisa de | Docker e Docker Compose | Node.js 20 | Go (backend) e Node.js + yarn (frontend) |
| Passos | `git clone`, `.env` (password, cookies), `docker compose build` e `up` | `npm clean-install`, `npm run build`, conta `admin` com o `mongo-init.js`, arrancar à mão (`node server/index.js`) | `go build` (backend), `yarn install` e `yarn build` (frontend), copiar para `public/` |
| Tempo de compilação | não medido aqui (feito no setup, ponto 1) | **23 s** (clone 5 s, `npm ci` 10 s, build 8 s) | backend em segundos; frontend **26 s** (uma 1.ª tentativa falhou ao fim de 2 min 40 s por falta de rede) |
| Disco | **8,2 GB** de imagens Docker + 4 GB de cache de build (`docker system df`) | **153 MB** + 167 MB do Node | dentro do Free5GC: **753 MB** (com as 9 funções) + 1,3 GB de módulos Go + 283 MB do Go + Node |
| Corre como | 7 containers (incl. GenieACS e um simulador SAS, sem uso aqui) | 1 processo Node | 1 processo Go |
| RAM em funcionamento | **~1,0 a 2,1 GB**, conforme há quanto tempo corre (o GenieACS vai de ~0,66 a 1,7 GB; [ponto 7.1.1](guiao_ponto7.md)) | não medida | não medida |
| Mexe no sistema | Sim: drop-ins do systemd para as funções do Open5GS (CPU, swap), `sysctl`, regras nftables, reescreve o `prometheus.yml` ([5.1](guiao_ponto5.md)) | Não | Não |
| Problemas encontrados | Horas 5 h adiantadas (TZ do container), tráfego só com `dev:` no `upf.yaml` ([5.3](guiao_ponto5.md)) | Com o Node 20 precisou de `NODE_OPTIONS=--openssl-legacy-provider` no build | O `Makefile` oficial corre `sudo corepack enable` a meio: falha sem terminal. Compilado à mão sem sudo |
| Conta por omissão | a definida no `.env` | `admin` (password por omissão da documentação do Open5GS) | `admin` (password por omissão da documentação do Free5GC) |

Scripts: [scripts/p10_interfaces.sh](../scripts/p10_interfaces.sh) arranca a WebUI (9999) e a WebConsole (5000) ao lado do NMS (8888).

---

## 10.2 As três ferramentas

| Critério | WebConsole do Free5GC | WebUI do Open5GS | open5gs-nms |
|---|---|---|---|
| **Subscritores** | Criar, editar, apagar; **vários de uma vez** (campo de número de UEs, IMSIs seguidos) e apagar vários selecionados; perfis (modelos). API REST: **100 subscritores em 0,5 s** (medido, [10.3](#103-os-dois-cores)) | Criar, editar, apagar, **um de cada vez**; perfis. ~10 min para 100 à mão ([guião 3-4, 3.4](guiao_ponto3_4.md), colega B) | Criar, editar, apagar, grupos, alterações em massa (APN, IPs, MSISDN), gerador de SIMs ([guião 3-4, 3.3](guiao_ponto3_4.md), colega B) |
| **Estado em tempo real** | Página *UEs status*: UEs registados (pede ao AMF pela API OAM) e sessões PDU de cada um (ao SMF). **Sem atualização automática** (código: `StatusList.tsx`, sem temporizador) | Não tem | Dashboard, RAN, Topology; recolha de 3, 15 e 30 s ([5.4](guiao_ponto5.md), [5.5](guiao_ponto5.md)) |
| **Configuração das funções** | Não | Não | Sim: edita os YAML do Open5GS e aplica ([guião 1-2](guiao_ponto1_2.md), colega A) |
| **Controlo de serviços** | Não | Não | Sim: start, stop, restart pelo systemd, por função ou todas ([5.1](guiao_ponto5.md)) |
| **Métricas** | Não. O AMF do Free5GC v4.3.0 tem código de métricas Prometheus (`internal/metrics/`), mas não estão ativas na configuração usada nem há gráficos na WebConsole | Não | Prometheus + Grafana já montados; tráfego só depois de `dev: ogstun` ([5.2](guiao_ponto5.md), [5.3](guiao_ponto5.md)) |
| **Logs** | Não | Não | Live Logs por função e Major Events ([5.1](guiao_ponto5.md)) |
| **Topologia** | Não | Não | Diagrama fixo 4G/5G com cores de estado ([5.1](guiao_ponto5.md)) |
| **Outros** | Multi-*tenant* (utilizadores por inquilino), registos de taxação (*charging*) | Contas de utilizador | Módulos de 2G/3G, IMS, SMS, SAS, DNS, … (sem uso num core 5G de laboratório) |
| **Peso** (10.1) | Leve em execução, pesado de compilar (Go + Node + módulos) | O mais leve | O mais pesado: ~8 GB de disco, ~2 GB de RAM, mexe no sistema |

Verificado: WebConsole e WebUI pelo código-fonte das versões compiladas (rotas e páginas: `webconsole/frontend/src/App.tsx` e `pages/`, `webui/src/containers` e `components`) e pela API da WebConsole (criação dos 100 subscritores); o NMS nos pontos 5 e 7.

**Em resumo:** a WebUI e a WebConsole são **ferramentas de subscritores** (a WebConsole com uma página de estado dos UEs e criação em massa); o NMS é o único que **gere a rede**: configuração, serviços, métricas, logs e topologia, a troco de ser muito mais pesado e de trazer módulos que aqui não servem.

---

## 10.3 Os dois cores

### SCP
| | Open5GS 2.8.0 | Free5GC v4.3.0 |
|---|---|---|
| Comunicação entre funções | **Pelo SCP** (127.0.0.200): cada pedido SBI aparece duas vezes na captura, para o SCP e do SCP para o destino ([5.5](guiao_ponto5.md)) | **Direta**: cada função descobre a outra no NRF e fala com ela. O registo funcionou sem nenhum SCP a correr (só `nrf amf smf udr pcf udm nssf ausf`) |
| Função mais carregada com 100 registos (10 corridas) | **SCP: 41 ± 4 %** de um core; NRF 0,3 % | **NRF: 108 ± 12 %** (mais de um core) |

Sem SCP, o trabalho de encaminhamento passa para o NRF (descoberta) e para as próprias funções. A captura que compara as duas formas está no ponto 8 (colega D).

### AMBR
Medido pelo colega B, nos dois cores, com o mesmo UERANSIM ([guião 3-4, 4.4 e 4.5](guiao_ponto3_4.md)):
**nenhuma das duas UPF aplica o Session-AMBR** (nem a do Open5GS, nem a do Free5GC com `gtp5g`, esta na VM do colega B). No downlink as duas mandam ao gNB o dobro do AMBR; quem corta é o gNB do UERANSIM, nos dois casos.

### Tempos de registo
Mesmo método do [ponto 7](guiao_ponto7.md): `nr-ue -n N`, todos os UEs ao mesmo tempo, IMSIs 101 em diante, mesmo PC, mesmo UERANSIM. O Free5GC correu **sem a sua UPF** (o módulo `gtp5g`, de que ela precisa, não foi instalado neste PC; a UPF do Open5GS também estava parada, porque os dois cores não correm ao mesmo tempo): mede-se só o registo (até `Initial Registration is successful`).

[scripts/p10_free5gc_registo.sh](../scripts/p10_free5gc_registo.sh): pára o Open5GS, arranca o Free5GC, cria os 100 subscritores pela API da WebConsole, mede os três patamares e volta a arrancar o Open5GS. Resultados: [evidencias/medicoes/p10_free5gc_20261215_210411/](../evidencias/medicoes/p10_free5gc_20261215_210411/) ([resumo.txt](../evidencias/medicoes/p10_free5gc_20261215_210411/resumo.txt)). Open5GS: [ponto 7](guiao_ponto7.md).

**10 corridas de cada core**, uma de cada vez, com o mesmo método e os mesmos intervalos do [7.1.1](guiao_ponto7.md) (a amostra é a corrida; IC 95 % pela t de Student, n = 10):
```bash
REPETICOES=10 ./scripts/p10_free5gc_registo.sh
python3 scripts/p07_estatistica.py evidencias/medicoes/p10_free5gc_20261216_174503
```
Free5GC: [evidencias/medicoes/p10_free5gc_20261216_174503/](../evidencias/medicoes/p10_free5gc_20261216_174503/) ([estatistica.md](../evidencias/medicoes/p10_free5gc_20261216_174503/estatistica.md)). Open5GS: [evidencias/medicoes/p07_20261216_162629/](../evidencias/medicoes/p07_20261216_162629/) ([estatistica.md](../evidencias/medicoes/p07_20261216_162629/estatistica.md)).

| Registo: mediana dos UEs (média ± IC 95 %, 10 corridas) | Open5GS | Free5GC | Intervalos sobrepõem-se? |
|---|---|---|---|
| 10 UEs | **0,051 ± 0,007 s** (0,044–0,058) | 0,092 ± 0,028 s (0,064–0,120) | Não: **o Open5GS é mais rápido** |
| 50 UEs | 0,208 ± 0,017 s (0,191–0,225) | 0,253 ± 0,057 s (0,196–0,310) | **Sim: sem diferença significativa** |
| 100 UEs | 0,512 ± 0,059 s (0,453–0,571) | 0,451 ± 0,039 s (0,412–0,490) | **Sim: sem diferença significativa** |

| Também por corrida (média ± IC 95 %) | Open5GS 10 / 50 / 100 | Free5GC 10 / 50 / 100 |
|---|---|---|
| UEs registados | 10 / 50 / 100 em todas | 10 / 50 / 100 em todas |
| Último UE registado (s) | 0,81 ± 0,85 / 2,56 ± 0,02 / 2,64 ± 0,03 | 1,94 ± 1,35 / 3,12 ± 1,40 / 2,74 ± 0,04 |
| UEs com *cell selection failure* (UERANSIM) | 0 ± 1 / 8 ± 4 / 20 ± 7 | 0 ± 0 / 10 ± 4 / 29 ± 6 |
| UEs com ressincronização do SQN | 0 / 0 / 0 | 1 ± 2 / 4 ± 9 / 5 ± 11 |

| CPU máxima com 100 UEs (% de um core, média ± IC 95 %) | Open5GS | Free5GC |
|---|---|---|
| NRF | 0,3 ± 0,3 | **107,6 ± 11,5** |
| SCP | **41,0 ± 4,2** | (não existe) |
| UDR | 10,8 ± 1,2 | 57,5 ± 7,6 |
| UDM | 19,8 ± 2,0 | 54,5 ± 7,1 |
| MongoDB | 26,7 ± 2,8 | 51,7 ± 6,2 |
| AMF | 27,0 ± 3,3 | 50,1 ± 5,7 |
| SMF | 13,3 ± 1,4 | 18,0 ± 1,9 |
| AUSF | 5,5 ± 1,0 | 11,6 ± 3,3 |
| RAM máx. AMF (MB) | 43,8 ± 0,6 | 74,2 ± 4,2 |

- **Os dois registam os 100 UEs** em todas as corridas, e as caudas de ~2,6 s são do UERANSIM nos dois (*cell selection failure*).
- **Tempo de registo: só com 10 UEs há diferença significativa** (Open5GS mais rápido). Com 50 e 100 UEs os intervalos sobrepõem-se: os dados não permitem dizer que um core regista mais depressa do que o outro.
- **CPU: o Free5GC gasta cerca do dobro**, com intervalos que não se sobrepõem em nenhuma função. O ponto quente é o NRF, que passa de um core inteiro (as funções do Free5GC são em Go e podem usar vários threads): sem SCP, cada função pergunta ao NRF onde está a outra. No Open5GS o trabalho concentra-se no SCP e o NRF fica a ~0 %.
- **Ressalva:** o Free5GC correu **sem a sua UPF**, por isso as sessões PDU falham logo e o core tem menos trabalho do que o Open5GS, onde os primeiros UEs já pedem sessões (SMF, PCF e a UPF do Open5GS) enquanto os últimos se registam. Com 100 UEs isto desfavorece o Open5GS no tempo e na CPU. Mesmo assim o Free5GC gastou mais CPU; quanto da diferença vem da falta de UPF não foi medido (para isso seria preciso o Free5GC com UPF, ou seja, o módulo `gtp5g`).
- **A primeira corrida enganava.** Com uma só corrida de cada (15/12) tinha-se concluído que o Open5GS era um pouco mais rápido com 50 e 100 UEs (0,32 vs 0,38 s e 0,52 vs 0,59 s). Nessa corrida os dois cores tinham muitas ressincronizações do SQN (40 UEs com 50 e 50 com 100); com 10 corridas a diferença desaparece. Os dados dessa primeira corrida continuam em [p10_free5gc_20261215_210411](../evidencias/medicoes/p10_free5gc_20261215_210411/).

---

## 10.4 Falta
- [ ] (Opcional) Screenshots das três interfaces lado a lado (`./scripts/p10_interfaces.sh`; login feito pelo utilizador).
- [ ] (Opcional) RAM da WebUI e da WebConsole em funcionamento.
