# Ponto 6 — Estatística das falhas

Amostra de 60 ensaios. Cada célula com tempos mostra a média ± a meia largura do IC de 95 %, o desvio-padrão (DP) e o número de observações (n). Os tempos estão em segundos e o IC usa a distribuição t de Student. Os intervalos são aproximados e descrevem a incerteza nesta VM.

O relógio começa no pedido de paragem ou no envio do sinal. Para repor o serviço nos ensaios que precisaram de *Start*, esperámos cerca de 7 s. Esse tempo está incluído.

## Deteção e reposição do processo

| Ensaio | Inativo no systemd | Inativo na API | Inativo em Services | Ativo no systemd com novo PID |
|---|---|---|---|---|
| UPF · NMS | 0,11 ± 0,12 (DP 0,11, n=6) | 0,36 ± 0,01 (DP 0,01, n=6) | 3,16 ± 1,14 (DP 1,08, n=6) | 7,24 ± 0,02 (DP 0,02, n=6) |
| UPF · sinal | 0,24 ± 0,09 (DP 0,09, n=6) | 0,37 ± 0,02 (DP 0,02, n=6) | 2,50 ± 0,58 (DP 0,36, n=4) | 2,17 ± 0,07 (DP 0,07, n=6) |
| SMF · NMS | 0,23 ± 0,11 (DP 0,10, n=6) | 0,38 ± 0,04 (DP 0,04, n=6) | 2,54 ± 0,69 (DP 0,66, n=6) | 7,22 ± 0,02 (DP 0,02, n=6) |
| SMF · sinal | 0,22 ± 0,10 (DP 0,09, n=6) | 0,36 ± 0,01 (DP 0,01, n=6) | 2,40 ± 0,50 (DP 0,32, n=4) | 2,14 ± 0,04 (DP 0,03, n=6) |
| AMF · NMS | 0,18 ± 0,12 (DP 0,11, n=6) | 0,36 ± 0,01 (DP 0,01, n=6) | 3,17 ± 0,68 (DP 0,65, n=6) | 7,23 ± 0,05 (DP 0,05, n=6) |
| AMF · sinal | 0,24 ± 0,08 (DP 0,08, n=6) | 0,35 ± 0,02 (DP 0,01, n=6) | 2,00 ± 0,20 (DP 0,08, n=3) | 2,17 ± 0,05 (DP 0,04, n=6) |
| NRF · NMS | 0,20 ± 0,11 (DP 0,10, n=6) | 0,39 ± 0,02 (DP 0,02, n=6) | 4,36 ± 0,85 (DP 0,81, n=6) | 7,24 ± 0,05 (DP 0,05, n=6) |
| NRF · sinal | 0,15 ± 0,14 (DP 0,13, n=6) | 0,39 ± 0,01 (DP 0,01, n=6) | 2,43 ± 1,70 (DP 0,19, n=2) | 2,18 ± 0,04 (DP 0,04, n=6) |
| MongoDB · NMS | 0,22 ± 0,09 (DP 0,09, n=6) | 0,63 ± 0,61 (DP 0,58, n=6) | 3,55 ± 1,73 (DP 1,65, n=6) | 7,21 ± 0,05 (DP 0,04, n=6) |
| MongoDB · sinal | 0,26 ± 0,10 (DP 0,09, n=6) | 0,47 ± 0,14 (DP 0,13, n=6) | 3,96 ± 1,48 (DP 1,41, n=6) | 7,23 ± 0,02 (DP 0,02, n=6) |

A API mostrou o serviço inativo em 60/60 ensaios. As atualizações de **Services** mostraram esse estado em 49/60.

O n das colunas de deteção indica em quantos ensaios apareceu o estado inativo. Um travessão indica que o evento ficou por observar. Houve pelo menos uma consulta à API sem estado utilizável em 2/60 ensaios. O WebSocket manteve-se ligado e recebeu estados do serviço em 60 dos 60 ensaios.

## Tráfego e registo dos UEs

| Ensaio | Corte do ping | Primeira resposta após o corte | Do processo ativo à resposta | Registo do UE novo | PDU do UE novo | Start via systemd | Relançamento do gNB/UE | Reinício do core |
|---|---:|---|---|---:|---:|---:|---:|---:|
| UPF · NMS | 6/6 | 13,30 ± 0,10 (DP 0,10, n=6) | 6,06 ± 0,11 (DP 0,11, n=6) | 6/6 | 0/6 | 0/6 | 0/6 | 0/6 |
| UPF · sinal | 6/6 | 13,53 ± 0,56 (DP 0,53, n=6) | 11,36 ± 0,60 (DP 0,57, n=6) | 6/6 | 6/6 | 0/6 | 0/6 | 0/6 |
| SMF · NMS | 6/6 | 26,40 ± 0,11 (DP 0,11, n=6) | 19,18 ± 0,12 (DP 0,11, n=6) | 6/6 | 0/6 | 0/6 | 6/6 | 0/6 |
| SMF · sinal | 6/6 | 68,91 ± 0,22 (DP 0,18, n=5) | 66,77 ± 0,19 (DP 0,15, n=5) | 6/6 | 0/6 | 0/6 | 6/6 | 6/6 |
| AMF · NMS | 0/6 | — | — | 0/6 | 0/6 | 0/6 | 6/6 | 0/6 |
| AMF · sinal | 0/6 | — | — | 0/6 | 0/6 | 0/6 | 6/6 | 0/6 |
| NRF · NMS | 0/6 | — | — | 6/6 | 6/6 | 0/6 | 0/6 | 0/6 |
| NRF · sinal | 0/6 | — | — | 6/6 | 6/6 | 0/6 | 0/6 | 0/6 |
| MongoDB · NMS | 1/6 | 26,47 (n=1) | 19,22 (n=1) | 0/6 | 0/6 | 0/6 | 1/6 | 0/6 |
| MongoDB · sinal | 0/6 | — | — | 0/6 | 0/6 | 6/6 | 0/6 | 0/6 |

O tempo da primeira resposta é relativo ao início da falha. A média usa os ensaios em que houve corte observado e uma resposta posterior. A diferença para o instante em que o processo ficou ativo é calculada dentro de cada ensaio. Contámos um corte quando faltou pelo menos uma resposta ao ping antes de relançar o gNB. Chegou uma nova resposta em 24/25 dos ensaios com corte. O registo e a PDU do UE novo foram lidos antes do *Start* manual ou no fim da janela, após reinício automático.

## Reposição de N2 após falha do AMF

O gNB e o UE foram relançados quando o AMF voltou e continuava sem gNB ligado. O tempo termina na consulta em que o gNB volta a aparecer, já com o ping confirmado.

| Ensaio | gNB ligado após relançamento |
|---|---|
| AMF · NMS | 16,03 ± 0,07 (DP 0,06, n=6) |
| AMF · sinal | 16,00 ± 0,04 (DP 0,04, n=6) |
