# Parte D — Falhas e privacidade SUCI

Joao Abrunhosa

## Ponto 6 — Como medir uma falha

Usar um gNB e dois subscritores de teste. Deixar o primeiro UE ligado com um ping contínuo e arrancar o segundo quando o serviço falhar. Assim dá para ver se a falha afeta a sessão em curso, o novo registo ou ambos. Anotar quando a falha começou, quando apareceu no NMS e quando o UE voltou a ter resposta ao ping. Guardar também a captura de N2, N4 e GTP-U e registar o que foi preciso fazer para recuperar.

Testar cada serviço duas vezes. Primeiro, carregar em *Stop* na página **Services** e usar *Start* para o repor depois da medição. Na segunda vez, terminar só o processo principal com `systemctl kill --kill-who=main --signal=KILL <unidade>`. Dar tempo ao systemd para o reiniciar e usar *Start* se o serviço continuar parado. Antes do ensaio seguinte, confirmar que o primeiro UE volta a receber respostas ao ping.

| Função | Unidade do laboratório | O que comparar |
|---|---|---|
| UPF | `open5gs-upfd` | Ping existente e mensagens PFCP entre SMF e UPF. |
| SMF | `open5gs-smfd` | Continuidade dos túneis já instalados e possibilidade de criar uma sessão nova. |
| AMF | `open5gs-amfd` | Perda da associação SCTP no gNB, registo do segundo UE e reconexão do gNB. |
| NRF | `open5gs-nrfd` | Tráfego existente e pedidos novos que precisem de descoberta de funções. |
| MongoDB | `mongod` | Tráfego existente, consulta do subscritor no UDR e conclusão do novo registo. |

O estado `active` do systemd indica que o processo está a correr. O ping permite testar o plano de dados. O registo e a criação de uma sessão PDU no segundo UE testam o plano de controlo. Como **Services** recebe atualizações periódicas, uma falha breve pode ser visível nos logs ou na mudança de PID e passar despercebida na página.

### Resultados medidos

Ensaios de 14/12/2026 com Open5GS 2.8.0, NMS `2d4dbeb`, UERANSIM 3.4.0 e gNB1. Usámos o PLMN `001/01` configurado no ponto 2. O UE `…001` fez ping para `8.8.8.8` e o UE11 (`…011`) do ponto 3 tentou registar-se depois de cada falha. [Configuração do ponto 2](guiao_ponto1_2.md) e [subscritores do ponto 3](guiao_ponto3_4.md).

Os tempos contam a partir do *Stop* ou do sinal. A coluna **Inativo (API)** marca a primeira consulta que encontrou o serviço inativo. **Inativo (Services)** marca a primeira atualização com esse estado no WebSocket da página. **Serviço ativo** é a primeira confirmação pela API de que o processo voltou a arrancar. Nos ensaios com *Stop*, esperámos cerca de 7 s até repor o serviço. O resultado do novo UE foi lido antes do *Start* manual ou no fim da observação, quando houve reinício automático.

| Ensaio | Inativo (API) | Inativo (Services) | Serviço ativo | Primeira resposta após corte | Novo UE (registo/PDU) | Intervenção |
|---|---:|---:|---:|---:|---|---|
| UPF · NMS | 0,12 s | 1,78 s | 7,26 s | 14,31 s | sim / não | Start no NMS |
| UPF · `kill` | 0,11 s | 1,22 s | 2,36 s | 11,79 s | sim / sim | nenhuma |
| SMF · NMS | 0,25 s | 1,24 s | 7,49 s | 47,36 s | sim / não | Start, gNB/UE e reposição ordenada de UPF → SMF → AMF |
| SMF · `kill` | 0,08 s | 2,65 s | 2,33 s | 26,33 s | sim / sim | gNB/UE |
| AMF · NMS | 0,08 s | 5,14 s | 7,15 s | Sem corte observado | não / não | Start no NMS |
| AMF · `kill` | 0,06 s | 2,16 s | 2,21 s | Sem corte observado | não / não | nenhuma na sessão existente |
| NRF · NMS | 0,08 s | 3,28 s | 7,09 s | Sem corte observado | sim / sim | Start no NMS |
| NRF · `kill` | 0,09 s | — | 2,22 s | Sem corte observado | sim / sim | nenhuma |
| MongoDB · NMS | 0,31 s | 2,30 s | 7,84 s | Sem corte observado | não / não | Start no NMS |
| MongoDB · `kill` | 0,07 s | 3,33 s | 7,47 s | Sem corte observado | não / não | Start manual, `Restart=no` |

No ensaio do SMF por sinal, a API já mostrava o novo PID quando chegou a atualização de **Services** com o estado inativo. Os dois canais recolhem e entregam o estado em momentos diferentes. [UPF via NMS](../evidencias/medicoes/p06_upf_nms.jsonl), [UPF por sinal](../evidencias/medicoes/p06_upf_kill.jsonl), [SMF via NMS](../evidencias/medicoes/p06_smf_nms.jsonl) e [SMF por sinal](../evidencias/medicoes/p06_smf_kill.jsonl).

A UPF encaminha o tráfego do UE. Quando parou, o ping ficou sem resposta. O segundo UE registou-se no AMF e o `smf.log` registou `No PFCP session establishment response` na primeira tentativa de abrir sessão. A nova tentativa resultou depois de repormos a UPF. As tramas 73 e 74 mostram a reposição da associação PFCP no ensaio pelo NMS. No ensaio por sinal, houve quase 10 s entre o reinício do processo e o regresso do ping. [Captura da paragem da UPF](../evidencias/capturas/p06_upf_nms.pcapng).

O SMF gere as sessões PDU. Com o SMF parado, o segundo UE registou-se, mas ficou sem sessão. No ensaio pelo NMS, o ping do primeiro UE continuou durante a paragem e perdeu-se depois de o SMF voltar a arrancar. O primeiro reinício do gNB e do UE deu `PDU Session Establishment Reject [NETWORK_FAILURE]` no log. O ping voltou depois de repormos UPF, SMF e AMF por essa ordem e de voltarmos a arrancar o gNB e o UE.

Quando o AMF parou, o gNB perdeu N2. As tramas 23 e 24 mostram `SHUTDOWN` e `SHUTDOWN_ACK` no SCTP. Mesmo depois de arrancar, o AMF ainda indicava zero gNB ligados. O segundo UE ficou sem registo e o ping do primeiro continuou pelo túnel GTP-U que já estava montado. [Captura da paragem pelo NMS](../evidencias/capturas/p06_amf_nms.pcapng), [medição via NMS](../evidencias/medicoes/p06_amf_nms.jsonl) e [medição por sinal](../evidencias/medicoes/p06_amf_kill.jsonl).

Repetimos a falha do AMF para medir a recuperação de N2. O gNB continuava ausente quando voltámos a lançar o simulador. A ligação N2 regressou aos 15,77 s no ensaio pelo NMS e aos 15,55 s no ensaio por sinal, e voltámos a obter respostas ao ping. Os dois tempos incluem a espera antes de relançar o gNB e o UE. [Reposição via NMS](../evidencias/medicoes/p06_amf_repor_n2_nms.jsonl) e [reposição por sinal](../evidencias/medicoes/p06_amf_repor_n2_kill.jsonl).

Com o NRF parado, o segundo UE ainda conseguiu registar-se e abrir sessão antes do *Start*. O NRF serve para descobrir funções, e neste ensaio as funções já estavam inicializadas. Por sinal, a falha passou entre duas atualizações de **Services**, embora a API a tenha registado. [NRF via NMS](../evidencias/medicoes/p06_nrf_nms.jsonl) e [NRF por sinal](../evidencias/medicoes/p06_nrf_kill.jsonl).

Sem MongoDB, o segundo UE ficou sem registo. Nos dois ensaios, o `udr.log` registou `Cannot find SUPI in DB` e o AMF rejeitou o pedido. O primeiro UE continuou a receber respostas ao ping pelo túnel que já tinha. [MongoDB via NMS](../evidencias/medicoes/p06_mongodb_nms.jsonl) e [MongoDB por sinal](../evidencias/medicoes/p06_mongodb_kill.jsonl).

### Repetições e tratamento estatístico

A 16/12/2026, repetimos os ensaios em seis blocos, com as dez combinações de serviço e método de paragem em cada bloco. Baralhámos a ordem dentro de cada bloco. Antes de cada falha, reiniciámos a UPF, o SMF e o AMF, arrancámos o gNB e confirmámos que o primeiro UE tinha uma sessão a responder ao ping. Mantivemos o PLMN `001/01`, os mesmos dois UEs e o mesmo destino de ping. A unidade de análise foi o ensaio completo.

Um script registou os tempos com o relógio monotónico da VM. Consultámos o systemd em intervalos de cerca de 250 ms. As consultas à API do NMS estavam espaçadas 500 ms, com um limite de 800 ms para esperar pela resposta. Também registámos as atualizações que chegaram pelo WebSocket de **Services**. Os tempos medem a primeira observação em cada canal. Ao fim de 7 s, pedimos *Start* para serviços que continuavam parados. Observámos cada ensaio por pelo menos 15 s e prolongámos a recolha quando foi necessário relançar o gNB ou repor o tráfego.

Ao fim da janela inicial, demos ao ping até 10 s para recuperar. Quando foi preciso relançar o gNB e o UE, o limite passou a 18 s após o relançamento. Se continuava sem resposta, repusemos a UPF, o SMF e o AMF, relançámos de novo o gNB e o UE e esperámos mais 25 s. Para medir N2 nos ensaios do AMF, relançámos o gNB quando o AMF estava ativo e continuava sem gNB ligado.

As tabelas dão a média, o desvio-padrão e o intervalo de confiança de 95 % por serviço e método. O número de observações acompanha cada estimativa. Uma perda de resposta da API ou um corte de tráfego que não chegou a ser observado têm resultados próprios nas contagens. [Tabelas dos 60 ensaios](../evidencias/medicoes/p06_estatistica.md) e [dados de cada ensaio](../evidencias/medicoes/p06_repeticoes.jsonl).

Quando parámos a UPF por sinal, o processo voltou a estar ativo em média aos 2,17 s. O ping só voltou aos 13,53 s. A diferença, calculada em cada repetição, foi de 11,36 s em média (IC 95 % de 10,77 a 11,96 s). Nas seis repetições do SMF por sinal, foi preciso repor a UPF, o SMF e o AMF. Em cinco delas voltou a haver resposta ao ping. A sexta chegou ao fim da observação sem resposta.

Para recalcular as tabelas com SciPy instalado, correr `python3 scripts/estatistica_p06.py` na pasta do projeto.

### FCAPS — Fault

Nas 60 repetições, a API mostrou o estado inativo em todos os ensaios e as atualizações de **Services** mostraram-no em 49. O estado passou despercebido na página em 11 das 24 paragens por sinal com reinício automático. Na demonstração, a mudança de estado vê-se na linha da UPF. [UPF ativa](../evidencias/screenshots/p06_servico_upf_ativo.png) e [UPF inativa](../evidencias/screenshots/p06_servico_upf_inativo.png).

Em **Major Events**, apareceu `pdu_session_down` para o UE11, que tentou abrir uma sessão durante a falha da UPF. Como se viu no ponto 5, esse evento também pode corresponder a uma tentativa falhada de abrir sessão. Durante a recuperação do SMF, apareceu `radio_disconnect` quando relançámos o gNB. O canal de eventos ficou ligado nos testes do AMF e do MongoDB, mas nessas janelas não apareceu nenhum evento classificado.

A página ajuda a localizar o serviço que caiu. Para saber o que aconteceu aos UEs, cruzámos o estado com o ping, o registo e a captura. No ensaio do ponto 2 com um IP errado no AMF, o NMS deu o *Apply* como bem-sucedido e o AMF ficou inativo. [Medição do ponto 2](../evidencias/medicoes/p02_amf_ip_errado.txt).

## Ponto 9 — SUCI de perfil A

1. Em **SUCI Keys**, escolher **Generate Key** e o **Profile A (X25519)**. Registar o ID da chave e usar a chave pública de 32 bytes no UE. A chave privada fica no UDM.
2. Reiniciar o UDM para carregar o novo `hnet`. Copiar `cm-ue.yaml` para um ficheiro local separado e configurar `protectionScheme: 1`, `homeNetworkPublicKey` e `homeNetworkPublicKeyId` com os valores do NMS. Usar o mesmo IMSI, K e OPc de teste nos dois cenários.
3. Capturar o arranque de um processo novo do UE com `protectionScheme: 0`. Repetir com `protectionScheme: 1`, mantendo PLMN e gNB. Em cada teste, verificar que o registo é aceite e que o UE obtém sessão PDU.
4. No Wireshark, filtrar `nas_5gs.mm.message_type == 0x41`. Com o esquema 0, lê-se o MSIN em `nas_5gs.mm.suci.supi_null_scheme`. Com o perfil A, o MSIN segue protegido em `nas_5gs.mm.suci.scheme_output`. Continuam visíveis a identificação da rede de origem, o indicador de encaminhamento, o ID do esquema e o ID da chave.

O SUCI protege a parte individual da identidade no pedido inicial. A cifra posterior do NAS e a proteção do plano de dados são decisões separadas da rede.

### Resultado medido

O NMS gerou uma chave de perfil A com o ID 7. A chave privada ficou no UDM, num ficheiro com leitura reservada ao `root` e ao grupo `open5gs`. Nos dois ensaios, o UE registou-se, abriu uma sessão PDU e recebeu respostas ao ping. [Identificador da chave](../evidencias/medicoes/p09_perfil_a.json).

| Trama 1 do Registration Request | Esquema | Identificador da chave | MSIN legível | Saída do esquema | Imagem do Wireshark |
|---|---:|---:|---|---|---|
| [Esquema nulo](../evidencias/capturas/p09_suci_esquema_0.pcapng) | 0 | 0 | `0000000001` | — | [MSIN em claro](../evidencias/screenshots/p09_suci_esquema_0.png) |
| [Perfil A](../evidencias/capturas/p09_suci_esquema_1.pcapng) | 1 | 7 | — | Dados protegidos em `nas_5gs.mm.suci.scheme_output` | [Identidade protegida](../evidencias/screenshots/p09_suci_esquema_1.png) |

```bash
for captura in evidencias/capturas/p09_suci_esquema_*.pcapng; do
  tshark -r "$captura" -Y 'nas_5gs.mm.message_type == 0x41' -T fields \
    -e nas_5gs.mm.suci.scheme_id -e nas_5gs.mm.suci.pki \
    -e nas_5gs.mm.suci.supi_null_scheme -e nas_5gs.mm.suci.scheme_output
done
```

## Apresentação — Parte D

- **Primeiro minuto.** Com o ping a correr no UE, parar a UPF em **Services**. Mostrar o que mudou na página e nos **Major Events** e confirmar que o ping ficou sem resposta. Voltar a arrancar o serviço e assinalar quando regressa o tráfego.
- **Segundo minuto.** Abrir um `PFCP Session Establishment Request` e mostrar PDR, FAR e QER. Passar ao pedido e à resposta do ping em GTP-U e acabar com os dois *Registration Requests* para mostrar que parte da identidade fica protegida.

Na discussão de *Fault*, usar os tempos da UPF para mostrar quanto demoraram a deteção e a recuperação. O *Apply* com o IP errado dá outro exemplo de por que vale a pena confirmar o estado depois de uma ação.

Usámos o Codex para preparar o laboratório, automatizar medições e ajudar a analisar as capturas e a rever o guião.
