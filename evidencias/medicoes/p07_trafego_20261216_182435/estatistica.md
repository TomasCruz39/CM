# Ponto 7: tipos de tráfego, 5 corridas (p07_trafego_20261216_182435)

Valores: média ± meia-largura do IC 95 % (t de Student, n = nº de corridas). Débitos em Mbit/s, somados pelos clientes iperf3 válidos; ping em ms (mediana e percentil 95 de cada corrida).

**falhados**: clientes iperf3 que terminaram com erro, em todas as corridas. Nesses testes o total enviado/recebido só soma os clientes válidos e fica abaixo da taxa pedida.

| tipo | sentido | UEs | taxa pedida | enviado | recebido | perda UDP % | jitter ms | falhados | ping mediana | ping p95 | ping perdidos % |
|---|---|---|---|---|---|---|---|---|---|---|---|
| repouso | - | 0 | - | - | - | - | - | 0/0 | 1.362 ± 0.46 | 2.138 ± 0.43 | 0 ± 0 |
| tcp | downlink | 1 | - | 946 ± 89 | 944.2 ± 88 | - | - | 0/5 | 20.32 ± 13 | 37.12 ± 14 | 0 ± 0 |
| tcp | downlink | 5 | - | 927.6 ± 1.3e+02 | 919.5 ± 1.2e+02 | - | - | 0/25 | 108 ± 12 | 163.2 ± 33 | 0 ± 0 |
| tcp | downlink | 10 | - | 932.7 ± 63 | 917.1 ± 62 | - | - | 0/50 | 105.2 ± 6.2 | 160.8 ± 13 | 0.2516 ± 0.43 |
| tcp | downlink | 20 | - | 939.2 ± 70 | 915.9 ± 71 | - | - | 0/100 | 112 ± 4.9 | 162.2 ± 19 | 0.1258 ± 0.35 |
| tcp | uplink | 1 | - | 955.3 ± 2e+02 | 953.5 ± 2e+02 | - | - | 0/5 | 3.504 ± 4.1 | 12.73 ± 7.2 | 0 ± 0 |
| tcp | uplink | 5 | - | 965.5 ± 1.1e+02 | 961.2 ± 1.1e+02 | - | - | 0/25 | 14.24 ± 1.4 | 21.12 ± 1.9 | 0 ± 0 |
| tcp | uplink | 10 | - | 931.9 ± 1.1e+02 | 925.9 ± 1.1e+02 | - | - | 0/50 | 16.48 ± 2.4 | 25.34 ± 4.5 | 0 ± 0 |
| tcp | uplink | 20 | - | 914.3 ± 83 | 906.5 ± 82 | - | - | 0/100 | 19.46 ± 1.9 | 31.04 ± 4.6 | 0.125 ± 0.35 |
| udp | downlink | 10 | 200 | 200 ± 0.0014 | 200 ± 0.0044 | 0 ± 0 | 0.01713 ± 0.012 | 0/50 | 0.2206 ± 0.0095 | 1.64 ± 0.53 | 0 ± 0 |
| udp | downlink | 10 | 400 | 400 ± 0.001 | 400 ± 0.0054 | 0 ± 0 | 0.02886 ± 0.011 | 0/50 | 0.288 ± 0.045 | 1.592 ± 0.32 | 0 ± 0 |
| udp | downlink | 10 | 600 | 600 ± 0.002 | 598.2 ± 4.5 | 0.2408 ± 0.67 | 0.0604 ± 0.034 | 0/50 | 3.861 ± 8.4 | 44.25 ± 97 | 0 ± 0 |
| udp | downlink | 10 | 800 | 752 ± 89 | 737.3 ± 75 | 1.227 ± 1.4 | 0.06829 ± 0.025 | 3/50 | 24.05 ± 36 | 136.1 ± 1.1e+02 | 0.5522 ± 1 |
| udp | downlink | 10 | 1000 | 720 ± 2.4e+02 | 709.6 ± 2.3e+02 | 0.9751 ± 2.7 | 0.04171 ± 0.033 | 14/50 | 34.62 ± 1.1e+02 | 72.05 ± 2.1e+02 | 20.92 ± 55 |
| udp | downlink | 10 | 1200 | 864 ± 2.9e+02 | 833.5 ± 2.7e+02 | 1.373 ± 3.2 | 0.04124 ± 0.052 | 14/50 | 24.32 ± 36 | 387.3 ± 1.1e+03 | 24.07 ± 54 |
| udp | uplink | 10 | 200 | 200 ± 0.0012 | 200 ± 0.0022 | 0 ± 0 | 0.02297 ± 0.013 | 0/50 | 0.2164 ± 0.023 | 1.331 ± 0.43 | 0.1869 ± 0.52 |
| udp | uplink | 10 | 400 | 400 ± 0.0025 | 400 ± 0.012 | 0 ± 0 | 0.04518 ± 0.047 | 0/50 | 0.2797 ± 0.026 | 1.593 ± 0.66 | 0 ± 0 |
| udp | uplink | 10 | 600 | 600 ± 0.0046 | 585.5 ± 25 | 0.04585 ± 0.082 | 0.09758 ± 0.0075 | 0/50 | 308.8 ± 6.2e+02 | 677.6 ± 1.1e+03 | 0.1835 ± 0.51 |
| udp | uplink | 10 | 800 | 752 ± 89 | 670.4 ± 1.5e+02 | 0.7858 ± 1.6 | 0.1054 ± 0.048 | 3/50 | 1748 ± 2.8e+03 | 3575 ± 2.7e+03 | 18.63 ± 34 |
| udp | uplink | 10 | 1000 | 720 ± 2.4e+02 | 642.5 ± 3e+02 | 2.684 ± 4.2 | 0.07051 ± 0.03 | 14/50 | 139.8 ± 2.1e+02 | 2660 ± 3.2e+03 | 28.97 ± 33 |
| udp | uplink | 10 | 1200 | 864 ± 2.9e+02 | 824.2 ± 2.5e+02 | 0.2358 ± 0.52 | 0.08641 ± 0.12 | 14/50 | 727.9 ± 1.1e+03 | 1578 ± 2.5e+03 | 20 ± 56 |

## Valores por corrida

| corrida | teste | enviado | recebido | perda % | válidos | falhados | ping mediana |
|---|---|---|---|---|---|---|---|
| corrida_1 | tcp_1_0_downlink | 944 | 942 | nan | 1 | 0 | 9.19 |
| corrida_2 | tcp_1_0_downlink | 995 | 993 | nan | 1 | 0 | 9.06 |
| corrida_3 | tcp_1_0_downlink | 834 | 832 | nan | 1 | 0 | 31.70 |
| corrida_4 | tcp_1_0_downlink | 1018 | 1016 | nan | 1 | 0 | 22.85 |
| corrida_5 | tcp_1_0_downlink | 939 | 938 | nan | 1 | 0 | 28.80 |
| corrida_1 | tcp_5_0_downlink | 923 | 914 | nan | 5 | 0 | 109.00 |
| corrida_2 | tcp_5_0_downlink | 947 | 938 | nan | 5 | 0 | 108.00 |
| corrida_3 | tcp_5_0_downlink | 781 | 775 | nan | 5 | 0 | 118.00 |
| corrida_4 | tcp_5_0_downlink | 922 | 914 | nan | 5 | 0 | 113.00 |
| corrida_5 | tcp_5_0_downlink | 1065 | 1057 | nan | 5 | 0 | 92.15 |
| corrida_1 | tcp_10_0_downlink | 877 | 863 | nan | 10 | 0 | 113.00 |
| corrida_2 | tcp_10_0_downlink | 955 | 940 | nan | 10 | 0 | 99.80 |
| corrida_3 | tcp_10_0_downlink | 885 | 870 | nan | 10 | 0 | 106.00 |
| corrida_4 | tcp_10_0_downlink | 949 | 933 | nan | 10 | 0 | 105.00 |
| corrida_5 | tcp_10_0_downlink | 997 | 980 | nan | 10 | 0 | 102.00 |
| corrida_1 | tcp_20_0_downlink | 890 | 866 | nan | 20 | 0 | 111.00 |
| corrida_2 | tcp_20_0_downlink | 1026 | 1005 | nan | 20 | 0 | 107.00 |
| corrida_3 | tcp_20_0_downlink | 962 | 939 | nan | 20 | 0 | 110.00 |
| corrida_4 | tcp_20_0_downlink | 921 | 897 | nan | 20 | 0 | 116.00 |
| corrida_5 | tcp_20_0_downlink | 897 | 873 | nan | 20 | 0 | 116.00 |
| corrida_1 | tcp_1_0_uplink | 1029 | 1027 | nan | 1 | 0 | 5.07 |
| corrida_2 | tcp_1_0_uplink | 1029 | 1027 | nan | 1 | 0 | 0.51 |
| corrida_3 | tcp_1_0_uplink | 674 | 672 | nan | 1 | 0 | 8.62 |
| corrida_4 | tcp_1_0_uplink | 1028 | 1026 | nan | 1 | 0 | 1.38 |
| corrida_5 | tcp_1_0_uplink | 1017 | 1015 | nan | 1 | 0 | 1.94 |
| corrida_1 | tcp_5_0_uplink | 860 | 856 | nan | 5 | 0 | 15.30 |
| corrida_2 | tcp_5_0_uplink | 1084 | 1080 | nan | 5 | 0 | 12.70 |
| corrida_3 | tcp_5_0_uplink | 898 | 894 | nan | 5 | 0 | 15.50 |
| corrida_4 | tcp_5_0_uplink | 998 | 994 | nan | 5 | 0 | 14.00 |
| corrida_5 | tcp_5_0_uplink | 988 | 982 | nan | 5 | 0 | 13.70 |
| corrida_1 | tcp_10_0_uplink | 878 | 872 | nan | 10 | 0 | 18.00 |
| corrida_2 | tcp_10_0_uplink | 1003 | 996 | nan | 10 | 0 | 14.70 |
| corrida_3 | tcp_10_0_uplink | 826 | 820 | nan | 10 | 0 | 19.00 |
| corrida_4 | tcp_10_0_uplink | 1030 | 1026 | nan | 10 | 0 | 14.70 |
| corrida_5 | tcp_10_0_uplink | 921 | 915 | nan | 10 | 0 | 16.00 |
| corrida_1 | tcp_20_0_uplink | 898 | 891 | nan | 20 | 0 | 19.60 |
| corrida_2 | tcp_20_0_uplink | 971 | 963 | nan | 20 | 0 | 17.80 |
| corrida_3 | tcp_20_0_uplink | 806 | 800 | nan | 20 | 0 | 21.30 |
| corrida_4 | tcp_20_0_uplink | 967 | 957 | nan | 20 | 0 | 20.60 |
| corrida_5 | tcp_20_0_uplink | 929 | 921 | nan | 20 | 0 | 18.00 |
| corrida_1 | udp_10_200_downlink | 200 | 200 | 0.000 | 10 | 0 | 0.23 |
| corrida_2 | udp_10_200_downlink | 200 | 200 | 0.000 | 10 | 0 | 0.21 |
| corrida_3 | udp_10_200_downlink | 200 | 200 | 0.000 | 10 | 0 | 0.22 |
| corrida_4 | udp_10_200_downlink | 200 | 200 | 0.000 | 10 | 0 | 0.21 |
| corrida_5 | udp_10_200_downlink | 200 | 200 | 0.000 | 10 | 0 | 0.22 |
| corrida_1 | udp_10_400_downlink | 400 | 400 | 0.000 | 10 | 0 | 0.31 |
| corrida_2 | udp_10_400_downlink | 400 | 400 | 0.000 | 10 | 0 | 0.26 |
| corrida_3 | udp_10_400_downlink | 400 | 400 | 0.000 | 10 | 0 | 0.34 |
| corrida_4 | udp_10_400_downlink | 400 | 400 | 0.000 | 10 | 0 | 0.27 |
| corrida_5 | udp_10_400_downlink | 400 | 400 | 0.000 | 10 | 0 | 0.26 |
| corrida_1 | udp_10_600_downlink | 600 | 600 | 0.000 | 10 | 0 | 1.95 |
| corrida_2 | udp_10_600_downlink | 600 | 600 | 0.000 | 10 | 0 | 0.38 |
| corrida_3 | udp_10_600_downlink | 600 | 592 | 1.204 | 10 | 0 | 15.85 |
| corrida_4 | udp_10_600_downlink | 600 | 600 | 0.000 | 10 | 0 | 0.52 |
| corrida_5 | udp_10_600_downlink | 600 | 600 | 0.000 | 10 | 0 | 0.61 |
| corrida_1 | udp_10_800_downlink | 720 | 717 | 0.098 | 9 | 1 | 2.06 |
| corrida_2 | udp_10_800_downlink | 800 | 769 | 2.595 | 10 | 0 | 60.20 |
| corrida_3 | udp_10_800_downlink | 640 | 639 | 0.000 | 8 | 2 | 1.46 |
| corrida_4 | udp_10_800_downlink | 800 | 781 | 1.604 | 10 | 0 | 5.83 |
| corrida_5 | udp_10_800_downlink | 800 | 781 | 1.836 | 10 | 0 | 50.70 |
| corrida_1 | udp_10_1000_downlink | 900 | 900 | 0.000 | 9 | 1 | 2.75 |
| corrida_2 | udp_10_1000_downlink | 800 | 750 | 4.875 | 8 | 2 | 135.00 |
| corrida_3 | udp_10_1000_downlink | 800 | 800 | 0.000 | 8 | 2 | 0.48 |
| corrida_4 | udp_10_1000_downlink | 700 | 698 | 0.000 | 7 | 3 | nan |
| corrida_5 | udp_10_1000_downlink | 400 | 400 | 0.000 | 4 | 6 | 0.25 |
| corrida_1 | udp_10_1200_downlink | 1080 | 1068 | 0.816 | 9 | 1 | 26.95 |
| corrida_2 | udp_10_1200_downlink | 960 | 826 | 5.984 | 8 | 2 | 54.50 |
| corrida_3 | udp_10_1200_downlink | 960 | 954 | 0.067 | 8 | 2 | 15.60 |
| corrida_4 | udp_10_1200_downlink | 840 | 840 | 0.000 | 7 | 3 | nan |
| corrida_5 | udp_10_1200_downlink | 480 | 480 | 0.000 | 4 | 6 | 0.22 |
| corrida_1 | udp_10_200_uplink | 200 | 200 | 0.000 | 10 | 0 | 0.23 |
| corrida_2 | udp_10_200_uplink | 200 | 200 | 0.000 | 10 | 0 | 0.20 |
| corrida_3 | udp_10_200_uplink | 200 | 200 | 0.000 | 10 | 0 | 0.24 |
| corrida_4 | udp_10_200_uplink | 200 | 200 | 0.000 | 10 | 0 | 0.20 |
| corrida_5 | udp_10_200_uplink | 200 | 200 | 0.000 | 10 | 0 | 0.21 |
| corrida_1 | udp_10_400_uplink | 400 | 400 | 0.000 | 10 | 0 | 0.28 |
| corrida_2 | udp_10_400_uplink | 400 | 400 | 0.000 | 10 | 0 | 0.26 |
| corrida_3 | udp_10_400_uplink | 400 | 400 | 0.000 | 10 | 0 | 0.29 |
| corrida_4 | udp_10_400_uplink | 400 | 400 | 0.000 | 10 | 0 | 0.26 |
| corrida_5 | udp_10_400_uplink | 400 | 400 | 0.000 | 10 | 0 | 0.31 |
| corrida_1 | udp_10_600_uplink | 600 | 558 | 0.144 | 10 | 0 | 387.00 |
| corrida_2 | udp_10_600_uplink | 600 | 600 | 0.000 | 10 | 0 | 0.40 |
| corrida_3 | udp_10_600_uplink | 600 | 570 | 0.085 | 10 | 0 | 1154.50 |
| corrida_4 | udp_10_600_uplink | 600 | 600 | 0.000 | 10 | 0 | 0.55 |
| corrida_5 | udp_10_600_uplink | 600 | 600 | 0.000 | 10 | 0 | 1.79 |
| corrida_1 | udp_10_800_uplink | 720 | 643 | 0.657 | 9 | 1 | 3224.00 |
| corrida_2 | udp_10_800_uplink | 800 | 752 | 0.076 | 10 | 0 | 12.80 |
| corrida_3 | udp_10_800_uplink | 640 | 469 | 3.021 | 8 | 2 | 5059.50 |
| corrida_4 | udp_10_800_uplink | 800 | 739 | 0.135 | 10 | 0 | 19.20 |
| corrida_5 | udp_10_800_uplink | 800 | 748 | 0.041 | 10 | 0 | 425.50 |
| corrida_1 | udp_10_1000_uplink | 900 | 900 | 0.000 | 9 | 1 | 4.46 |
| corrida_2 | udp_10_1000_uplink | 800 | 661 | 1.801 | 8 | 2 | 407.00 |
| corrida_3 | udp_10_1000_uplink | 800 | 800 | 0.000 | 8 | 2 | 0.67 |
| corrida_4 | udp_10_1000_uplink | 700 | 580 | 3.523 | 7 | 3 | 171.00 |
| corrida_5 | udp_10_1000_uplink | 400 | 273 | 8.094 | 4 | 6 | 116.00 |
| corrida_1 | udp_10_1200_uplink | 1080 | 988 | 0.212 | 9 | 1 | 1264.00 |
| corrida_2 | udp_10_1200_uplink | 960 | 867 | 0.967 | 8 | 2 | 1345.50 |
| corrida_3 | udp_10_1200_uplink | 960 | 947 | 0.000 | 8 | 2 | 302.00 |
| corrida_4 | udp_10_1200_uplink | 840 | 839 | 0.000 | 7 | 3 | nan |
| corrida_5 | udp_10_1200_uplink | 480 | 480 | 0.000 | 4 | 6 | 0.21 |
