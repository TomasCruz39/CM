# FCAPS: Accounting (parte B)

**Pergunta:** o NMS sabe quanto gasta cada cliente, para poder cobrar?
Avaliação do open5gs-nms (2d4dbeb) com o Open5GS 2.8.0, a 16/12/2026. Evidência: [`p11_accounting_20261216_155218.txt`](../evidencias/medicoes/p11_accounting_20261216_155218.txt), feita pelo [`accounting_teste.sh`](../scripts/accounting_teste.sh).

**Resposta curta:** em 5G, não. Não há cobrança 5G, e a contagem por subscritor só existe para UEs com IP fixo e só para o tráfego que sai para fora. Quando conta, conta ao byte.

---

## O que o NMS tem

| Página | O que faz | Serve para 5G? |
|---|---|---|
| **OCS / Charging Plans** | Cobrança em tempo real por Diameter Gy, com planos e limites | **Não.** A própria página diz que só cobre 4G: o SMF do Open5GS não tem cliente de cobrança 5G (Nchf) |
| **CDR** | Registos de chamadas (Asterisk, Kamailio) | Não: é voz, não dados |
| **Traffic History** | Bytes por subscritor (métricas `open5gs_subscriber_up/down_bytes_total`, guardadas 30 dias no Prometheus) | Em parte: ver a medição |

Como o Traffic History conta (código: `backend/src/application/use-cases/traffic-history/subscriber-ip-accounting.ts`):
- de 60 em 60 s lê os subscritores com **IP fixo na ficha** (`slice.session.ue.ipv4`);
- para cada um põe duas regras `nftables` com contador (`ip saddr` = up, `ip daddr` = down) na tabela `inet open5gs_nms_acct`, no **hook `forward`** do kernel.

## A medição

UE11 no gNB1 e UE12 como destino. Tráfego conhecido: 20 MiB por sentido entre os dois UEs (iperf3 `-n 20M`), e 1000 pings de 1000 bytes para o 8.8.8.8 (1000 × 1028 = 1 028 000 bytes IP por sentido, exatos).

| Caso | Entre UEs (20 MiB por sentido) | Para a internet (1 028 000 bytes por sentido) | Métricas no NMS |
|---|---|---|---|
| **A. IP da pool** (como no guião) | 0 / 0 | 0 / 0 | Nenhuma: não há regras |
| **B. IP fixo** (10.45.0.200) | 0 / 0 | **1 028 000 / 1 028 000** | up e down = 1 028 000 |

- **Com IP fixo, o tráfego para fora é contado exatamente** (erro 0 nos dois sentidos).
- **O tráfego entre UEs nunca é contado.** A `ogstun` também recebeu 0 bytes nesse teste: a UPF do Open5GS entrega diretamente de um UE para o outro, sem passar pelo kernel, por isso o hook `forward` não o vê.
- **Os UEs com IP da pool não têm contagem nenhuma**, e é assim por omissão: o NMS, a WebUI e os scripts criam os subscritores sem IP fixo. Para ter contagem é preciso dar um IP fixo a cada subscritor (por exemplo com o *Auto-Assign IPs* das ferramentas *bulk*, ver [3.3](guiao_ponto3_4.md)).

## Conclusão

| | Evidência |
|---|---|
| **Vantagem:** com IP fixo, a contagem por subscritor do tráfego para fora é exata, fica guardada 30 dias e aparece no Traffic History | Caso B |
| **Sem cobrança 5G:** o OCS é só 4G (Gy), porque o Open5GS não tem Nchf | Página OCS e código |
| **Sem contagem para IPs da pool,** que é o caso normal | Caso A |
| **Sem contagem do tráfego entre UEs,** que nunca chega ao kernel | Casos A e B, `ogstun` a 0 |
| **A contagem é por IP, não por sessão:** um subscritor com dois slices ou dois DNN só é contado nas sessões com IP fixo. Se um IP passar para outro subscritor, a contagem só muda na reconciliação seguinte (até 60 s) | Código |

Para cobrar em 5G, o operador teria de usar outra coisa (por exemplo um CHF externo, que o Open5GS não suporta) ou tirar os bytes do Prometheus com IPs fixos para todos.
