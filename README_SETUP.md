# Setup: do zero até ao fim do ponto 2

Para quem vai trabalhar nos pontos 3 a 11 no seu próprio PC. No fim ficas com o core, o NMS e o UERANSIM a funcionar, já com a
configuração do ponto 2 (PLMN 001/01, TAC 1, slices 1/010203 e 2/112233) e um UE com internet.

Conta com cerca de 1 hora, quase toda em downloads e compilação. Segue a ordem: cada passo depende dos anteriores.

| Componente | Versão usada | Para que serve |
|---|---|---|
| MongoDB | 8.0 | Guarda os subscritores |
| Open5GS | 2.8.0 (PPA) | O core 5G |
| open5gs-nms | commit `2d4dbeb` | O sistema de gestão que estamos a avaliar |
| UERANSIM | 3.4.0, commit `02672fc8` | Simula o gNB e os UEs |

Usei o Ubuntu 26 por isso se usarem outra distro não tenho 100% de certeza que é compatível mas qualquer coisa avisem

**Requisitos (o que precisam para correr isto tudo):** 4 GB de RAM, 20 GB livres em disco (as imagens Docker do NMS ocupam cerca de 10 Gigas). Tem de ser Linux ou uma VM com esse kernel

---

## 1. Programas base
```bash
sudo apt update
sudo apt install -y git curl gnupg software-properties-common \
  make gcc g++ libsctp-dev lksctp-tools iproute2 \
  python3 python3-yaml iperf3 iptables-persistent \
  docker.io docker-compose-v2 wireshark tshark
sudo snap install cmake --classic
```
- O `iptables-persistent` pergunta se queres guardar as regras atuais: selecionas que *Yes*. Se o `apt` avisar que vai remover o `ufw`, é porque os dois podem não conviver: aceita só, se não dependeres dele, em príncipio n tem problema.
- O Wireshark pergunta se utilizadores normais podem capturar: escolhe *Yes*. Se não perguntar, corre `sudo dpkg-reconfigure wireshark-common`.

Dá permissões ao teu utilizador para o Docker e o Wireshark (caso ainda não as tenhas dado):
```bash
sudo usermod -aG docker,wireshark $USER
```
**Termina a sessão e volta a entrar** (se não der renicia só). Confirma com `groups`: têm de aparecer `docker` e `wireshark`.

> Se já tens o Docker instalado a partir do site oficial (`docker-ce`), tira `docker.io docker-compose-v2` da lista: os dois entram em conflito.

## 2. Repositório do projeto
```bash
git clone https://github.com/TomasCruz39/CM.git ~/Projeto-CM
```
Todos os comandos `./scripts/...` correm dentro de `~/Projeto-CM`.

## 3. MongoDB
```bash
curl -fsSL https://www.mongodb.org/static/pgp/server-8.0.asc | \
  sudo gpg -o /usr/share/keyrings/mongodb-server-8.0.gpg --dearmor
echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-8.0.gpg ] https://repo.mongodb.org/apt/ubuntu noble/mongodb-org/8.0 multiverse" | \
  sudo tee /etc/apt/sources.list.d/mongodb-org-8.0.list
sudo apt update && sudo apt install -y mongodb-org
sudo systemctl enable --now mongod
systemctl is-active mongod        # active
```
O `noble` é o nome do Ubuntu 24.04; também funciona no 26.04.

## 4. Open5GS
```bash
sudo add-apt-repository -y ppa:open5gs/latest
sudo apt update && sudo apt install -y open5gs
open5gs-amfd -v                   # confirma a versão (usei a 2.8.0)
```

## 5. UERANSIM
```bash
git clone https://github.com/aligungr/UERANSIM ~/UERANSIM
cd ~/UERANSIM && git checkout 02672fc8 && make
ls build                          # nr-gnb, nr-ue, nr-cli
```

## 6. Rede, 4G e pastas do NMS
```bash
cd ~/Projeto-CM
sudo ./scripts/setup_ponto1.sh
```
O script pode ser corrido as vezes que for preciso. Faz o seguinte:

| O que faz | Porquê |
|---|---|
| Copia o `rt_tables` para `/etc/iproute2/` | No Ubuntu recente mudou de sítio e o UERANSIM não o encontra |
| Liga o IP forwarding e o NAT de `10.45.0.0/16` | Sem isto o UE regista-se mas não chega à internet |
| Aceita o tráfego da `ogstun` na firewall | O Docker pode bloquea lo |
| Desliga as funções de 4G | Não são precisas e o NMS volta a ligá-las a cada Apply, por isso é importante rodar sempre depois do Apply |
| Cria `/etc/open5gs/backups/` | O NMS guarda aí os backups |

Se fores usar o `ufw`, desliga-o (`sudo ufw disable`) ou abre as portas necessárias.

## 7. open5gs-nms
Usem todos o mesmo commit: o projeto muda quase todos os dias e os resultados deixariam de ser comparáveis.
```bash
git clone https://github.com/paulmataruso/open5gs-nms ~/open5gs-nms
cd ~/open5gs-nms && git checkout 2d4dbeb
cp .env.example .env
nano .env                         # define FIRST_RUN_PASSWORD e confirma COOKIE_SECURE=false
docker compose build              # esta parte demora um bocadinho
docker compose up -d
docker compose ps                 # nginx, backend, frontend, prometheus e grafana tem de estar "Up"
```

| Página | Endereço | Login |
|---|---|---|
| NMS | http://localhost:8888 | `admin` e a password do `FIRST_RUN_PASSWORD` |
| Grafana | http://localhost:3000 | `admin` / `open5gs`, se não mudaste no `.env` |
| Prometheus | http://localhost:9099 | sem login |

Nunca ponham o `.env` no repositório: tenham a vossa password.

## 8. Pôr a rede no estado do ponto 2
```bash
cd ~/Projeto-CM
sudo ./scripts/aplicar_config_ponto2.sh    # configura AMF, NRF e SMF, cria o subscritor e reinicia o core
cp configs/ueransim/*.yaml ~/UERANSIM/config/   # ficheiros do gNB e do UE
```
O primeiro script guarda antes a tua configuração em `/etc/open5gs/backups/antes_ponto2_<data>`.

Para perceber o que está a ser configurado, ou para fazer tudo à mão pelo NMS, vê [`docs/guiao_ponto1_2.md`](docs/guiao_ponto1_2.md).

## 9. Ligar o gNB e o UE
Um terminal para cada um, e **sempre o gNB primeiro** (porque senão vai dar chatices):
```bash
# Terminal 1: espera até veres o "NG Setup procedure is successful"
cd ~/UERANSIM && build/nr-gnb -c config/cm-gnb.yaml

# Terminal 2: espera pelo "TUN interface[uesimtun0, 10.45.0.x] is up in namespace[...]"
cd ~/UERANSIM && sudo build/nr-ue -c config/cm-ue.yaml
```

## 10. Confirmar
```bash
# Terminal 3
cd ~/Projeto-CM
sudo ./scripts/verificar.sh                # tem de acabar em "Tudo bem"
./scripts/ue.sh ping -c 5 8.8.8.8
```
Se deu "Tudo bem", então estás pronto para o teu ponto. Vai para o [README](README.md) para continuar.

## 11. Outros programas (só para as comparações dos pontos 3, 4 e 10)
Ficam fora do repositório, em `~/dl`. Os dois cores nunca correm ao mesmo tempo: o `scripts/free5gc.sh ligar` para o Open5GS e o `desligar` volta a ligá-lo.

| Programa | Versão | Para que serve |
|---|---|---|
| Free5GC | v4.3.0 | O segundo core, para comparar com o Open5GS (pontos 4 e 10) |
| gtp5g | v0.10.2 | Módulo do kernel da UPF do Free5GC (a v4.3.0 recusa o v0.10.3) |
| Go | 1.27.5 | Compilar o Free5GC |
| WebUI do Open5GS | v2.8.0 (`webui/` do código-fonte) | A interface oficial, para comparar com o NMS (pontos 3 e 10) |
| Node.js | 20 | Compilar e correr a WebUI |
| Python: `scipy`, `matplotlib` | as do Ubuntu | `scripts/estatistica.py` (IC, teste de Welch e gráficos) |

```bash
mkdir -p ~/dl && cd ~/dl
# Go e Free5GC (com a webconsole, que só serve para criar subscritores pela API)
curl -L https://go.dev/dl/go1.27.5.linux-amd64.tar.gz | tar xz
export PATH=$HOME/dl/go/bin:$PATH
git clone --recursive -b v4.3.0 -j 4 https://github.com/free5gc/free5gc.git
cd free5gc && make nrf amf smf udr pcf udm nssf ausf upf webconsole && cd ..
# gtp5g
git clone -b v0.10.2 https://github.com/free5gc/gtp5g.git
cd gtp5g && make && sudo make install && cd ..
# Node 20 e WebUI do Open5GS (o scripts/p10_interfaces.sh procura-os em ~/dl/node e ~/dl/open5gs)
curl -L https://nodejs.org/dist/v20.18.1/node-v20.18.1-linux-x64.tar.xz | tar xJ && mv node-v20.18.1-linux-x64 node
export PATH=$HOME/dl/node/bin:$PATH
curl -L https://github.com/open5gs/open5gs/archive/refs/tags/v2.8.0.tar.gz | tar xz && mv open5gs-2.8.0 open5gs
cd open5gs/webui && npm clean-install && npm run build && cd ~/dl
mongosh open5gs/docs/assets/webui/mongo-init.js   # cria a conta admin, se ainda não houver contas
# open5gs-dbctl (o scripts/subscritores_massa.sh procura-o em ~/open5gs-dbctl)
cp open5gs/misc/db/open5gs-dbctl ~/open5gs-dbctl
# Bibliotecas do estatistica.py
sudo apt install -y python3-scipy python3-matplotlib
# Arrancar a WebUI quando for precisa (fica a correr; Ctrl+C para parar)
(cd open5gs/webui && NODE_ENV=production HOSTNAME=0.0.0.0 PORT=9999 node server/index.js)   # http://<VM>:9999
```
Configuração do Free5GC: `configs/free5gc/` (explicada no [guião 4.5](docs/guiao_ponto3_4.md#45-free5gc-na-mesma-vm-para-a-coluna-do-free5gc)).

---

## No dia a dia
Depois de reiniciar o PC, o core e o NMS arrancam sozinhos. Só tens de repetir o passo 9.

| Script | Para que servem? |
|---|---|
| `sudo ./scripts/verificar.sh` | Diz o que está bem e o que falta. **É o primeiro a correr quando algo falha** |
| `./scripts/ue.sh <comando>` | Corre um comando dentro do UE (`ping`, `iperf3`, `ip addr`) |
| `./scripts/capturar.sh <nome>` | Captura para `evidencias/capturas/<nome>.pcapng` |
| `./scripts/medir_corte.sh <nome>` | Ping contínuo por isso tens de parar com `Ctrl+C` e no final diz quanto tempo a rede esteve cortada |
| `./scripts/diff_core.sh [antes] [depois]` | O que mudou na configuração do core, sem comentários nem formatação |
| `sudo ./scripts/setup_ponto1.sh` | Volta a desligar o 4G depois de um Apply no NMS |

## Se algo correr mal

| O que vês | Causa | Solução |
|---|---|---|
| `localhost:8888` não abre | Os containers não estão a correr | `cd ~/open5gs-nms && docker compose up -d`; ver `docker compose logs nginx backend --tail 50` |
| `permission denied` no Docker | Ainda não tens o grupo ativo | Terminar a sessão e voltar a entrar |
| `Could not open '/etc/iproute2/rt_tables'` | Falta o ficheiro | `sudo ./scripts/setup_ponto1.sh` e reinicia o UE |
| `PLMN selection failure, no cells in coverage` | O gNB está parado ou tem outro PLMN | Arrancar primeiro o gNB; usar só os ficheiros `cm-*` |
| NG Setup falha com `unknown-PLMN-or-SNPN` | O PLMN ou o TAC do gNB não estão na lista do AMF | `./scripts/verificar.sh` mostra a diferença |
| O UE liga-se mas o ping não passa | Falta o NAT, ou o UE não está num namespace | `sudo ./scripts/setup_ponto1.sh`; confirmar `useNamespace: true` no ficheiro do UE |
| `ping -I uesimtun0` diz que a interface não existe | Ela está no namespace do UE | `./scripts/ue.sh ping 8.8.8.8` |
| O UE perde a rede depois de um Apply | O gNB do UERANSIM não se volta a ligar ao AMF | Parar o UE e o gNB e arrancar de novo, primeiro o gNB |
| `Authentication failure (Synch failure)` no log do AMF | Ressincronização do SQN | É normal, o registo continua |
| `tshark: You don't have permission to read the file` | Aconteceu-nos com ficheiros dentro de `~/Desktop` | `cat ficheiro.pcapng \| tshark -r - -Y ngap` |
