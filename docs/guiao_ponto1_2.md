# Guião dos pontos 1 e 2

O que foi feito, passo a passo, e o resultado de cada teste. Serve para perceber, repetir ou apresentar estes pontos. (é mais para dar a explicar a minha parte)
Para só instalar e continuar o trabalho, usa o [README_SETUP](../README_SETUP.md), que chega ao mesmo estado mais depressa.
Se quiseres perceber o que fiz é uma leitura rápida ig

Os comandos `./scripts/...` correm na pasta do projeto.

---

## Ponto 1 — Montar a rede base

### 1.1 a 1.5 Instalação
Está no [README_SETUP](../README_SETUP.md), passos 1 a 7. **Não corram o passo 8**, que salta logo para o fim do ponto 2.

Os ficheiros do gNB e do UE para este ponto estão em `configs/ueransim/`: `cp configs/ueransim/*.yaml ~/UERANSIM/config/`.

### 1.6 Criar o subscritor
Na página Subscribers do NMS, criar o subscritor do UE de exemplo (slice SST 1, DNN `internet`):
IMSI `999700000000001`, K `465B5CE8B199B49FAA5F0A2EE238A6BC`, OPc `E8ED289DEBA952E4283B54E88E6183CA`.
Fazê-lo **só por um método**, para não haver IMSIs duplicados. A comparação com a WebUI e o `open5gs-dbctl` é do ponto 3.

### 1.7 Arrancar o gNB e o UE (um terminal para cada)
```bash
# Terminal 1 — captura (ponto 8)
./scripts/capturar.sh p01_registo_2

# Terminal 2 — gNB
cd ~/UERANSIM && build/nr-gnb -c config/open5gs-gnb.yaml
#   esperar pelo "NG Setup procedure is successful"

# Terminal 3 — UE
#   (ponto1-ue.yaml é o open5gs-ue.yaml com useNamespace: true)
cd ~/UERANSIM && sudo build/nr-ue -c config/ponto1-ue.yaml
#   esperar at+e: "TUN interface[uesimtun0, 10.45.0.x] is up in namespace[ueransim-...]"
```
Na primeira ligação é normal aparecer `Authentication failure (Synch failure)` no AMF: o SQN do UE e o do core
não coincidem, o UE manda AUTS, o core ressincroniza e o registo continua. Vale a pena mostrar isto na apresentação, acho.

**Porquê o namespace:** o UE e o core estão na mesma máquina. Sem namespace, o 10.45.0.x do UE é também um IP local, e quando o
pacote sai da UPF pela `ogstun` o kernel descarta-o (*martian source*). Com `useNamespace: true` a `uesimtun0` fica isolada,
por isso `ip addr` e `ping -I uesimtun0` não a veem por isso usa `./scripts/ue.sh <comando>`.

### 1.8 Testar
```bash
./scripts/ue.sh ping -c 5 8.8.8.8   # corre o ping dentro do UE
./scripts/verificar.sh            # sudo ./scripts/verificar.sh para verificar também o NAT
```

**Recolher:** dashboard do NMS com tudo a verde, gNB na página RAN, sessão do UE com IP 10.45.0.x, screenshot do ping e a captura do registo. As nossas estão em `evidencias/`.

---

## Ponto 2 — Configurar o core pelo NMS

### Resultados
A coluna do meio vem da leitura do código do NMS (`apply-config.ts`, `config-controller.ts`, `cross-service-validator.ts` e `ConfigPage.tsx`).

| Aspeto | O que o código faz | Testado |
|---|---|---|
| *Validate* | Valida os ficheiros que estão no disco, não as alterações por gravar. Não compara o AMF com o NRF | Com o AMF em 001/01 e o NRF em 999/70 deu "válido" |
| Validação no *Apply* | Desativada (comentada: *"schemas need updating"*) | Aceitou um IP que não existe |
| Diff antes do Apply | Não existe na página *Configuration* | Só aparece ao restaurar um backup |
| YAML inválido | O browser recusa a alteração | *Invalid YAML syntax* |
| Zeros à esquerda no *Text Editor* | `001` sem aspas é lido como `1` | Testada só a leitura do YAML (com aspas funciona) |
| Backup | Copia tudo para `/etc/open5gs/backups/config/AAAA-MM-DD-HHMM` antes de escrever | A hora é a do container (5 h a menos) |
| Restart | Reinicia tudo: mongodb → hss, pcrf → nrf, scp → ausf, udm, udr, pcf, nssf, bsf, sepp → upf, sgwu → smf, sgwc → amf, mme | 46 s, e o 4G volta a arrrancar |
| Rollback | Só se o comando `systemctl restart` falhar; se a função morrer a seguir, continua | Não houve rollback com o AMF em baixo |

### 2.0 Antes de mexer
A cópia dos originais está em `configs/open5gs/original/`. O PLMN só está ativo em `amf.yaml` (GUAMI, TAI e PLMN Support)
e em `nrf.yaml` (Serving PLMN); o do 4G está no `mme.yaml` e não se muda.

### 2.1 PLMN, TAC e slices (Form Editor)
No NMS, no menu **Configuration**, modo de **Form Editor**:

1. Separador **AMF**. O PLMN aparece três vezes e o formulário não copia de uma para as outras:
   - *GUAMI*: MCC `001`, MNC `01`
   - *TAI*: MCC `001`, MNC `01`, TAC `1`
   - *PLMN Support*: MCC `001`, MNC `01`; slice 1: SST `1`, SD `010203`; *Add Slice*: SST `2`, SD `112233`
2. **Não mexer ainda no NRF** (é o teste de coerência). *Apply Changes* e esperar pela mensagem de sucesso (cerca de 1 min).
3. Carregar em *Validate*. **Resultado:** diz que está válido, apesar de o NRF ter ficado em 999/70. (Há um aviso sobre o MME, que é esperado: o 4G continua em 999/70.)
   O `./scripts/verificar.sh` deteta a incoerência.
4. Separador **NRF** → *Serving PLMN*: `001` / `01`.
5. Separador **SMF** → secção dos slices (S-NSSAI): SST `1`, SD `010203`, DNN `internet`; *Add Slice*: SST `2`, SD `112233`, DNN `internet`.
6. *Apply Changes* outra vez. Depois:
   ```bash
   ./scripts/diff_core.sh                     # diff antes/depois
   sudo ./scripts/setup_ponto1.sh                                       # volta a parar o 4G
   ```

### 2.2 Subscritor, gNB e UE novos
1. Menu **Subscribers**: criar `001010000000001`, K `465B5CE8B199B49FAA5F0A2EE238A6BC`, OPc `E8ED289DEBA952E4283B54E88E6183CA`,
   slice SST `1` / SD `010203`, DNN `internet`.
2. Parar o gNB e o UE antigos (Ctrl+C) e arrancar com os ficheiros 001/01:
   ```bash
   cd ~/UERANSIM && build/nr-gnb -c config/cm-gnb.yaml          # terminal 1
   cd ~/UERANSIM && sudo build/nr-ue -c config/cm-ue.yaml       # terminal 2
   ```
3. `sudo ./scripts/verificar.sh`: PLMN, TAC, slices e ping, tudo OK.

**Pools de IP e slices (confirmado no `smf.yaml`):** no Open5GS, o pool de IP fica em `smf.session` e `upf.session`
(`subnet`, `gateway` e opcionalmente `dnn` e `dev`). **Não tem campo de slice.** O slice só entra na escolha do SMF
(`smf.info → s_nssai → dnn`). Para ter um pool por slice, é preciso um DNN diferente por slice (por exemplo `internet` e `internet2`,
com `10.45.0.0/16` e `10.46.0.0/16` e uma interface `ogstun2`) ou um SMF/UPF por slice (extra do ponto 9).
No Free5GC, o pool era definido por slice no `smfcfg.yaml`.

### 2.3 Text Editor e tempo de corte (2.3 e 2.4 num só Apply)
Com o UE ligado, medir o corte com uma alteração inofensiva:
1. Num terminal: `./scripts/medir_corte.sh p02_apply_2` e **deixá-lo a correr até ao passo 3** (o Ctrl+C só no fim)
2. No NMS, **Configuration → AMF → Text Editor**: mudar `network_name → short` (passámos de `Next` para `CM_project`). Confirmar que `mcc`, `mnc` e `sd`
   continuam entre aspas. *Apply Changes*.
3. Quando o NMS disser que o Apply acabou, anotar a hora e esperar uns 30 s para ver se o ping volta sozinho.
   Se não voltar (o gNB do UERANSIM não se volta a ligar ao AMF), parar o UE e o gNB com Ctrl+C e arrancar primeiro o gNB e depois o UE.
   O `medir_corte.sh` continua a medir. Quando o ping voltar, Ctrl+C. Anotar que foi preciso intervir: o corte inclui esse tempo.

   **Resultado:** 39,2 s de corte; foi preciso reiniciar o gNB à mão (`evidencias/medicoes/p02_tempo_corte.txt`). É uma medição única, que inclui o nosso tempo de reação.
   O valor a usar é o da comparação com 10 repetições, em baixo.
4. Ordem dos restarts e backups:
   ```bash
   journalctl -u 'open5gs-*' -u mongod --since "15 min ago" -o short-precise | grep -E "Started|Stopping"
   ls /etc/open5gs/backups/config
   ```

#### Comparação: quanto custa o NMS reiniciar tudo?
Três condições, 10 repetições cada: **A** = Apply no NMS, **B** = reiniciar só o AMF, **C** = a ordem e as pausas do NMS, sem as funções 4G.

1. Parar o gNB e o UE, se estiverem a correr. No terminal 3, `sudo ./scripts/religar_ran.sh`, que fica aberto até ao fim. Arranca o gNB e o UE e volta a ligá-los sempre que o AMF
   reinicia, para o corte não incluir o tempo de reação de uma pessoa.
2. Para cada condição, começar a medição no terminal 1, fazer os restarts e, no fim, Ctrl+C no terminal 1:

   | | Terminal 1: `INTERVALO=0.05 LIMIAR=0.3 ./scripts/medir_corte.sh` ... | Restarts |
   |---|---|---|
   | **A** | `p02_corte_A_nms 10.45.0.1` | 10 Applies no NMS, com uns 10 s entre eles. Para ativar o botão, escrever uma letra num campo e apagá-la |
   | **B** | `p02_corte_B_amf 10.45.0.1` | Terminal 2: `sudo ./scripts/reiniciar_core.sh amf 10` |
   | **C** | `p02_corte_C_5g 10.45.0.1` | Terminal 2: `sudo ./scripts/reiniciar_core.sh 5g 10` |

   Os ficheiros destes nomes já existem no repositório e o script não os substitui: para repetir, usar outros nomes.
3. Estatística (média, IC 95 % com a t de Student e teste de Welch):
   ```bash
   python3 scripts/estatistica_p02.py -n 10 evidencias/medicoes/p02_corte_{A_nms,B_amf,C_5g}.txt
   ```

**Escolhas do método:**
- O ping vai para o `10.45.0.1` (o core) e não para a internet, para uma falha da internet não contar como corte.
- O ping é de 50 em 50 ms porque o corte da B é de cerca de meio segundo. O valor medido fica ligeiramente acima do real: num teste simulado, um corte de 0,70 s deu entre 0,75 e 0,82 s.
- Num primeiro teste da B, os cortes deram 2,75 s e 0,50 s. Pelos logs, o `religar_ran.sh` tentava ligar o gNB antes de o AMF aceitar ligações e depois esperava 2 s.
  Corrigimos o script e só depois fizemos as medições finais.

**Resultado:** A = 12,89 ± 0,04 s, B = 0,50 ± 0,04 s, C = 6,77 ± 0,05 s (`evidencias/medicoes/p02_estatistica_ABC.txt`). As conclusões estão no
[README](../README.md#ponto-2-configurar-o-core-pelo-nms).

### 2.5 Erros de propósito
**a) YAML inválido:** no *Text Editor*, apagar um `:`. Esperado: *Invalid YAML syntax*. Screenshot e recarregar a página **sem** fazer Apply.

**b) AMF num IP que não existe:** *Form Editor* → AMF → *NGAP Server (N2)* → Address `10.99.99.99` → *Apply Changes*. Depois ver:
```bash
systemctl status open5gs-amfd --no-pager
tail -n 20 /var/log/open5gs/amf.log
./scripts/diff_core.sh | grep -A8 ngap       # o IP voltou a 127.0.0.5? (houve rollback?)
```
**Resultado:** não houve rollback. O NMS registou `success: true, rollback: false` e o AMF ficou a reiniciar de 2 em 2 segundos
(`evidencias/medicoes/p02_amf_ip_errado.txt`). No browser apareceu um erro, mas a alteração foi aplicada na mesma. Repor com o 2.6.

**c) TAC do gNB fora da lista do AMF** (depois de repor o AMF e com o gNB normal parado):
```bash
./scripts/capturar.sh p02_tac_errado_2                                  # terminal 1
cd ~/UERANSIM && build/nr-gnb -c config/cm-gnb-tac-errado.yaml          # terminal 2
```
**Resultado:** NG Setup Failure com a causa `misc/unknown-PLMN-or-SNPN` (filtro `ngap` no Wireshark). O PLMN estava certo: o AMF procura o
par PLMN + TAC e não encontrou o TAC 7. No log do AMF aparece *Cannot find Served TAI*. Depois voltar ao `cm-gnb.yaml` e ao `cm-ue.yaml`.

### 2.6 Restaurar um backup
**Backup & Restore**: escolher o backup criado pelo Apply do teste b) (é a configuração de antes do erro). Ao restaurar, o NMS
mostra o **diff**: screenshot. Confirmar com `./scripts/verificar.sh` e `./scripts/diff_core.sh`.

---

## Comandos úteis

```bash
# reiniciar o core à mão pela ordem certa (NRF e SCP primeiro)
sudo systemctl restart open5gs-nrfd open5gs-scpd; sleep 2
for s in upfd smfd ausfd udmd udrd pcfd nssfd bsfd amfd; do sudo systemctl restart open5gs-$s; done

# logs em direto
tail -f /var/log/open5gs/amf.log /var/log/open5gs/smf.log

# subscritores no MongoDB
mongosh --quiet open5gs --eval 'db.subscribers.find({}, {_id:0, imsi:1, "slice.sst":1, "slice.sd":1}).toArray()'

# analisar capturas no terminal
cat evidencias/capturas/p01_registo.pcapng | tshark -r - -Y "ngap || nas-5gs"
cat evidencias/capturas/p02_tac_errado.pcapng | tshark -r - -Y "ngap.procedureCode == 21"   # NG Setup
```
