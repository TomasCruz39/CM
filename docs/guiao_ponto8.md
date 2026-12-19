# Ponto 8 — Análise no Wireshark

O ficheiro [`hosts`](../configs/wireshark/hosts) identifica as funções do Open5GS nas capturas. Nesta instalação, o SCP está em `127.0.0.200`. O gNB1, o NMS, o MongoDB e as ligações SBI de saída usam `127.0.0.1`, por isso convém olhar também para a porta e para a mensagem. O Free5GC reutiliza alguns destes endereços para outras funções.

```bash
perfil=$(mktemp -d)
cp configs/wireshark/hosts "$perfil/hosts"
wireshark -P "persconf:$perfil" -N n -r evidencias/capturas/p01_registo.pcapng
tshark -r evidencias/capturas/p01_registo.pcapng \
  -d tcp.port==7777,http2 -Y 'ngap || pfcp || http2.headers.path'
```

No Wireshark, usar **Analyze → Decode As** para definir HTTP/2 na porta TCP 7777. Em **Statistics → Flow Graph**, ativar a opção de limitar aos pacotes apresentados. O filtro `ngap || pfcp` deixa visíveis N2 e N4. Acrescentar `|| http2.headers.path` para incluir os pedidos SBI.

## Registo e sessão PDU

As tramas da tabela vêm da rede base do ponto 1, ainda com o PLMN `999/70`. O ponto 2 passou a rede para `001/01`, o PLMN que usámos na comparação SUCI. No Flow Graph estão as mensagens NGAP e PFCP do registo e da sessão PDU. [Captura da rede base](../evidencias/capturas/p01_registo.pcapng) e [Flow Graph do Wireshark](../evidencias/screenshots/p08_fluxo_registo_pdu.png).

| Tramas | Caminho | Mensagem e resultado |
|---|---|---|
| 50, 52 | gNB ↔ AMF | NG Setup Request e Response confirmam o estabelecimento da ligação N2. |
| 116 | UE → AMF via gNB | O `InitialUEMessage` leva o NAS Registration Request. O SUCI usa esquema nulo e o MSIN está legível. |
| 288, 291 | AMF ↔ UE via gNB | Desafio e resposta 5G-AKA seguem em NAS, transportado por NGAP. |
| 330, 333, 463, 464 | AMF ↔ gNB | Troca NAS seguida da criação do contexto no gNB. O NAS protegido aparece sem os campos internos decifrados nesta captura. |
| 540 | SBI → SMF | Pedido `POST /nsmf-pdusession/v1/sm-contexts` para criar o contexto da sessão. |
| 631, 632 | SMF ↔ UPF | PFCP Session Establishment Request e Response. O pedido tem PDR, FAR e QER. |
| 650, 661 | AMF ↔ gNB | NGAP PDU Session Resource Setup Request e Response. |
| 669, 670 | SMF ↔ UPF | PFCP Session Modification atualiza o encaminhamento com os dados do túnel do gNB. |

```mermaid
sequenceDiagram
    participant UE
    participant gNB
    participant AMF
    participant SMF
    participant UPF
    gNB->>AMF: 50 NG Setup Request
    AMF-->>gNB: 52 NG Setup Response
    UE->>gNB: NAS Registration Request
    gNB->>AMF: 116 Initial UE Message
    AMF-->>UE: 288 NAS Authentication Request via gNB
    UE->>AMF: 291 NAS Authentication Response via gNB
    AMF->>gNB: 463 Initial Context Setup Request
    gNB-->>AMF: 464 Initial Context Setup Response
    AMF->>SMF: 540 SBI Create SM Context
    SMF->>UPF: 631 PFCP Session Establishment Request
    UPF-->>SMF: 632 PFCP Session Establishment Response
    AMF->>gNB: 650 PDU Session Resource Setup Request
    gNB-->>AMF: 661 PDU Session Resource Setup Response
    SMF->>UPF: 669 PFCP Session Modification Request
    UPF-->>SMF: 670 PFCP Session Modification Response
```

Em N2, o NGAP segue em SCTP e leva as mensagens NAS entre o gNB e o AMF. Em N4, o PFCP permite ao SMF instalar regras na UPF. Na trama 631, os PDR 1 a 4 dizem que pacotes correspondem a cada regra, os FAR 1 a 3 definem o encaminhamento e o QER 1 leva os parâmetros de QoS. Para ver os IDs, filtrar por `frame.number == 631`. A trama mostra a sinalização da regra. O débito efetivo mede-se no plano de dados. [Medições do ponto 4](guiao_ponto3_4.md#ponto-4--topologia-do-guião-2-gnbs-3-ues-2-slices).

Para o UE11, a trama 1 da [captura Open5GS do ponto 4](../evidencias/capturas/p04_pfcp_20261213_132408.pcap) vai de `127.0.0.4` a `127.0.0.7` e tem `pfcp.ul_mbr=10000` e `pfcp.dl_mbr=20000`, em kbit/s. A trama 3 da [captura Free5GC do ponto 4](../evidencias/capturas/p04_free5gc_pfcp_20261213_132742.pcap) vai de `127.0.0.1` a `127.0.0.8` e tem os mesmos MBR. O perfil do UE12 surge na trama 5 do Open5GS e na trama 7 do Free5GC, com `100000/200000`. Estes pares comprovam a sinalização dos débitos configurados.

## GTP-U e falha de NG Setup

Em `p01_registo.pcapng`, usar `gtp && icmp`. Na trama 1284, o GTP-U segue sobre UDP na porta 2152. Por fora, o pacote vai do gNB `127.0.0.1` à UPF `127.0.0.7`, com TEID `0x0000e743`. Por dentro está o ICMP Echo Request do UE `10.45.0.4` para `8.8.8.8`. A captura apanhou cinco pedidos encapsulados, todos sem resposta registada.

A [captura local do ping](../evidencias/capturas/p08_ping_gtpu.pcapng) conserva só GTP-U com ICMP. Nas tramas 1 e 2, o pedido de `10.45.0.3` para `8.8.8.8` e a resposta correspondente têm TEID `0x0000e001` e `0x00000001`, respetivamente. No UE, `ip route get 8.8.8.8` confirmou a saída pela `uesimtun0`, com origem `10.45.0.3`.

Também há um pedido e uma resposta do ping na captura filtrada da Parte C. [Captura do ponto 5](../evidencias/capturas/p05_nms_vs_wireshark.pcapng).

```bash
tshark -r evidencias/capturas/p05_nms_vs_wireshark.pcapng -Y 'gtp && icmp' -T fields \
  -e frame.number -e ip.src -e ip.dst -e gtp.teid -e icmp.type -e icmp.seq
```

Na primeira sequência há o pedido 4746 (UE → destino, TEID `0x00008dee`) e a resposta 4759 (destino → UE, TEID `0x00000002`). A sequência ICMP é 1 nos dois sentidos. Os TEID diferem porque cada ponta atribui o seu identificador de receção.

Em [`p02_tac_errado.pcapng`](../evidencias/capturas/p02_tac_errado.pcapng), `ngap` isola o pedido 1190 e a falha 1192. Na resposta, `Cause → misc → unknown-PLMN` é o valor enviado pelo AMF quando a combinação de PLMN e TAC anunciada pelo gNB não é aceite. A captura `p02_amf_ip_errado.pcapng` documenta um cenário distinto e não contém mensagens NGAP.

## SBI e tráfego do NMS

As funções do core trocam pedidos SBI em HTTP/2, com dados em JSON. Depois do *Decode As*, usar `http2.headers.path` em `p01_registo.pcapng`. Nas tramas 252 e 254, vê-se o mesmo caminho `.../security-information/generate-auth-data` em dois saltos. O pedido chega primeiro ao SCP `127.0.0.200:7777`, que o encaminha para o UDM `127.0.0.12:7777`.

No Free5GC 4.3.0, o UE11 registou-se no gNB1 e abriu uma sessão PDU. No campo de destino dos pedidos HTTP/2 na porta 8000 já aparece a função final. Na trama 232, `ue-authentications` chega ao AUSF `127.0.0.9`. Na 267, `generate-auth-data` chega ao UDM `127.0.0.3`. Na 980, `sm-contexts` chega ao SMF `127.0.0.2`. Guardámos os endereços e caminhos do SBI para esta comparação e as mensagens NGAP e PFCP do mesmo ensaio. [Extração SBI](../evidencias/medicoes/p08_free5gc_sbi.txt) e [captura filtrada](../evidencias/capturas/p08_free5gc_ngap_pfcp.pcapng).

Na captura do ponto 5, o filtro `http.request.uri == "/ue-info" || http.request.uri == "/pdu-info"` mostra, por exemplo, a trama 162 para o AMF e a 182 para o SMF, ambas na porta 9090. São as consultas internas de estado que alimentam a página RAN.

No ensaio de aprovisionamento, inserimos 100 subscritores de teste e consultámos a lista no NMS. O comando `ss -Hntp dst 127.0.0.1:27017` associou as portas de origem 44148 e 55772 ao PID do backend, que conferimos com `docker inspect`. Para ver os cabeçalhos TCP no sentido NMS → MongoDB, usar o filtro abaixo. [Medição](../evidencias/medicoes/p08_provisionamento_mongodb.txt) e [captura](../evidencias/capturas/p08_provisionamento_mongodb.pcapng).

```text
tcp.dstport == 27017 && (tcp.srcport == 44148 || tcp.srcport == 55772)
```

## Cobertura dos cenários

| Ponto | Evidência analisada |
|---|---|
| 1 · Rede base | [Registo e sessão PDU](../evidencias/capturas/p01_registo.pcapng), [ping em GTP-U](../evidencias/capturas/p08_ping_gtpu.pcapng) |
| 2 · Configuração | [NG Setup Failure por TAC](../evidencias/capturas/p02_tac_errado.pcapng), [AMF com IP inválido](../evidencias/capturas/p02_amf_ip_errado.pcapng) |
| 3 · Subscritores | [Aprovisionamento e consulta do NMS](../evidencias/capturas/p08_provisionamento_mongodb.pcapng) |
| 4 · Topologia | [PFCP do Open5GS](../evidencias/capturas/p04_pfcp_20261213_132408.pcap), [PFCP do Free5GC](../evidencias/capturas/p04_free5gc_pfcp_20261213_132742.pcap) |
| 5 · Monitorização | [Consultas do NMS ao AMF e ao SMF](../evidencias/capturas/p05_nms_vs_wireshark.pcapng) |
| 6 · Falhas | Capturas `p06_*_nms.pcapng` e `p06_*_kill.pcapng`, uma por serviço e modo. Ver os [resultados](guiao_ponto6_9.md#resultados-medidos) |
| 7 · Escala | [10 UEs](../evidencias/capturas/p07_010ue.pcapng), [50 UEs](../evidencias/capturas/p07_050ue.pcapng), [100 UEs](../evidencias/capturas/p07_100ue.pcapng) |

Para analisar a sinalização do ponto 7, fizemos três ensaios com 10, 50 e 100 UEs. Em cada captura há um pedido e uma resposta de estabelecimento PFCP por sessão. Para os contar, usar `pfcp.msg_type == 50` para pedidos e `pfcp.msg_type == 51` para respostas. A Parte C mediu os tempos de registo, o consumo de recursos e o débito. [Contagem PFCP](../evidencias/medicoes/p07_capturas.json) e [guião do ponto 7](guiao_ponto7.md).
