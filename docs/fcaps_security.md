# FCAPS: Security (parte A)

**Pergunta:** o acesso ao NMS e os dados da rede estão protegidos?
Avaliação do open5gs-nms (2d4dbeb) com o Open5GS 2.8.0, a 17/12/2026, na nossa rede e com a instalação de origem. Evidências: [screenshot do login](../evidencias/screenshots/p11_login_http.png)
e ficheiros `p11_security_*` em [`evidencias/medicoes/`](../evidencias/medicoes/), feitos com o [`seguranca_nms.py`](../scripts/seguranca_nms.py).

**Resposta curta:** só em parte. Há login, limite de tentativas e dois perfis de utilizador, mas a password vai em claro, o limite pode ser contornado, um utilizador sem permissões
de administrador lê as chaves dos subscritores, e o container do NMS tem acesso total à máquina.

---

## Resultados

| Teste | Resultado | Evidência |
|---|---|---|
| **1.** A password vai em claro? | Sim. O NMS corre em HTTP, e o utilizador e a password leem-se no Wireshark | [screenshot](../evidencias/screenshots/p11_login_http.png) |
| **2a.** O limite de tentativas funciona? | Sim, pela porta 8888: aceita 10 passwords erradas e bloqueia a 11.ª, nos 5 IPs testados | [`limite`](../evidencias/medicoes/p11_security_limite_20261217_030811.txt) |
| **2b.** Quanto dura o bloqueio? | 901,4 ± 0,7 s desde a primeira falha (n = 5, IC 95 %), ou seja, 15 min | [`duracao`](../evidencias/medicoes/p11_security_duracao_20261217_030811.txt) |
| **2c.** O limite pode ser contornado? | Sim, pela porta 3001: 20 tentativas aceites em 20. Pela 8888, as mesmas 20 deram 10 aceites e 10 bloqueadas | [`direto`](../evidencias/medicoes/p11_security_direto_20261217_030811.txt) |
| **3.** O que pode fazer um *viewer*? | Não altera nada (as 3 escritas e a exportação foram recusadas), mas lê a configuração do AMF, a lista de utilizadores e a **K e a OPc** de um subscritor | [`viewer`](../evidencias/medicoes/p11_security_viewer_20261217_032357.txt) |
| **4.** Que acesso tem o container? | Total: `privileged`, `pid: host` e rede do host. É root na máquina e consegue ler o `/etc/shadow` | [`container`](../evidencias/medicoes/p11_security_container.txt) |

## O que concluímos

**O limite de tentativas é bom, mas só na porta 8888.** Aí, um atacante fica com 10 tentativas por cada 15 min e por IP. A porta 3001 é a do backend, que devia receber pedidos só do
nginx mas está aberta em todas as interfaces. O backend identifica quem faz o pedido pelo cabeçalho `X-Forwarded-For`. Pelo nginx, o IP verdadeiro é acrescentado ao cabeçalho e o limite
aguenta-se; sem passar por ele, basta inventar um IP em cada pedido para nunca ser bloqueado.

**O perfil *viewer* protege a escrita, não os segredos.** A K e a OPc são as chaves de autenticação do SIM: quem as tiver pode fazer-se passar por esse cliente. O NMS recusa ao *viewer* a
exportação de todos os subscritores, mas mostra-lhe as chaves na ficha de cada um, por isso a recusa protege pouco.

**As falhas somam-se.** Como o login vai em claro, quem conseguir ver o tráfego de um *viewer* até ao NMS fica com acesso às chaves dos subscritores.

**Controlar o NMS é controlar a máquina.** O NMS precisa de acesso ao host para reiniciar as funções do core pelo `systemctl`, mas tem muito mais do que isso, incluindo o `docker.sock`.
Uma falha de segurança no NMS atinge a máquina toda, e não só o core.

## Vantagens e desvantagens

| | Evidência |
|---|---|
| **Vantagem:** limite de tentativas que funciona pela porta normal | Testes 2a e 2b |
| **Vantagem:** perfis *admin* e *viewer*, verificados no servidor e não só na interface | Teste 3 |
| **Vantagem:** as passwords são guardadas com *hash* (bcrypt) e o MongoDB só aceita ligações locais | Código e `/etc/mongod.conf` |
| **Vantagem:** gera as chaves para o SUCI, que esconde a identidade do UE no registo | [Ponto 9](guiao_ponto6_9.md) |
| **Sem HTTPS de origem** | Teste 1 |
| **Backend exposto na porta 3001**, o que anula o limite de tentativas | Teste 2c |
| **K e OPc legíveis por quem não é administrador** | Teste 3 |
| **Container com acesso total à máquina** | Teste 4 |
| **Passwords fracas aceites:** só exige 8 caracteres. Aceitou `12345678` na conta de teste, já apagada | Código e screenshot |

À parte do NMS, a configuração do AMF prefere a NEA0 (cifra nula) e por isso a sinalização NAS não vai cifrada. Vai protegida contra alterações, com a NIA2. A NEA0 não diz respeito aos dados do utilizador.

## O que recomendamos
1. Servir o NMS em HTTPS.
2. Pôr o backend a ouvir só em `127.0.0.1`, ou fechar a porta 3001 na firewall.
3. Esconder a K e a OPc a quem não é administrador.
4. Dar ao container só as permissões de que precisa.

Enquanto isto não mudar, o NMS só deve ser usado numa rede de gestão isolada, nunca exposto à internet.

## Limitações
- Os testes foram feitos a partir do próprio PC. A porta 3001 respondeu no IP da rede local com a firewall desligada, mas não experimentámos a partir de outra máquina.
- No teste 2b, o script tentava de 2 em 2 s, e é isso que limita a precisão.
- O teste 3 cobre 7 operações, não todas as do NMS.
- As chaves da nossa rede são de exemplo e públicas. O risco existe numa rede com clientes reais.

## Como repetir
```bash
python3 scripts/seguranca_nms.py limite     # segundos
python3 scripts/seguranca_nms.py direto     # segundos
python3 scripts/seguranca_nms.py duracao    # cerca de 15 min
python3 scripts/seguranca_nms.py viewer     # pede uma conta viewer, criada em User Management
```
- **Login:** capturar com `dumpcap -i lo -f "tcp port 8888" -w ~/captura_login.pcapng`, entrar com uma conta de teste e filtrar por `http.request.uri contains "login"`. Não pôr a captura no
  repositório e apagar a conta no fim.
- **Container:** `docker inspect open5gs-nms-backend --format 'privileged={{.HostConfig.Privileged}} pid={{.HostConfig.PidMode}} network={{.HostConfig.NetworkMode}}'`
