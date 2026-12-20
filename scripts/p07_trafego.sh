#!/usr/bin/env bash
# Ponto 7, parte C: tipos de tráfego e latência sob carga, com repetições (uma corrida de cada vez).
#
#   ./scripts/p07_trafego.sh                         # 5 corridas (~30 min); pede a password do sudo
#   REPETICOES=2 ./scripts/p07_trafego.sh            # menos corridas
#   python3 scripts/p07_trafego_estatistica.py evidencias/medicoes/p07_trafego_<data>
#
# Em cada corrida:
#   1. Reinicia o SMF, a UPF e o AMF, arranca um gNB e liga 21 UEs (IMSIs 001010000000101 a ...121):
#      20 geram tráfego e o 21.º só faz ping (mede a latência que os outros sentem).
#   2. Arranca 20 servidores iperf3 no PC, em 10.45.0.1 (portas 5301 a 5320), do outro lado da UPF.
#   3. Latência em repouso: ping de 100 em 100 ms do 21.º UE para 10.45.0.1, 10 s.
#   4. TCP: 1, 5, 10 e 20 UEs ao mesmo tempo, sem limite (-b 0), uplink e downlink, SEGUNDOS s cada,
#      com o ping a correr ao mesmo tempo.
#   5. UDP: 10 UEs ao mesmo tempo a um débito total imposto (TAXAS_UDP, repartido pelos 10), datagramas de 1200 B,
#      uplink e downlink, SEG_UDP s cada, com o ping a correr. O UDP não abranda: mostra a perda e o jitter.
#   6. CPU de cada processo a cada segundo durante tudo.
# Resultados em evidencias/medicoes/p07_trafego_<data>/corrida_N/: testes.csv (uma linha por teste), JSON de cada
# cliente iperf3, ping_*.txt e processos.csv.
set -uo pipefail
[[ $EUID -eq 0 ]] || exec sudo --preserve-env=REPETICOES,SEGUNDOS,SEG_UDP,TAXAS_UDP,NIVEIS_TCP,RUN "$0" "$@"

REPETICOES=${REPETICOES:-5}
SEGUNDOS=${SEGUNDOS:-15}
SEG_UDP=${SEG_UDP:-10}
read -r -a TAXAS <<<"${TAXAS_UDP:-200 400 600 800 1000 1200}"   # Mbit/s no total
read -r -a NIVEIS <<<"${NIVEIS_TCP:-1 5 10 20}"
NUDP=10
NCARGA=20
PRIMEIRO=001010000000101
USER_HOME=$(getent passwd "${SUDO_USER:-$USER}" | cut -d: -f6)
UERANSIM=${UERANSIM:-$USER_HOME/UERANSIM}
PROJ=$(cd "$(dirname "$0")/.." && pwd)
CFG=$PROJ/configs/ueransim
BASE=${RUN:-$PROJ/evidencias/medicoes/p07_trafego_$(date +%Y%m%d_%H%M%S)}
[[ $BASE = /* ]] || BASE=$PROJ/$BASE
HZ=$(getconf CLK_TCK)
PORTA0=5301

pkill -x nr-ue; pkill -x nr-gnb
mkdir -p "$BASE"
PIDS=()
parar() { for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; PIDS=(); pkill -f "iperf3 -s -B 10.45.0.1 -p 53" 2>/dev/null; pkill -f "ping -i 0.1 10.45.0.1" 2>/dev/null; pkill -x nr-ue; pkill -x nr-gnb; }
trap 'parar; chown -R "${SUDO_USER:-root}:" "$BASE" 2>/dev/null' EXIT

agora() { date +%s.%N; }
metrica() { curl -s -m2 "http://$1:9090/metrics" | awk -v m="$2" '$1 == m {print $2}'; }
amostrar_processos() {
  declare -A ant
  echo "t,processo,pid,cpu_pct,rss_mb"
  while :; do
    local t; t=$(agora)
    for pid in $(pgrep -f '^/usr/bin/open5gs-|nr-gnb|nr-ue|/usr/bin/mongod|iperf3'); do
      { read -r -a s </proc/"$pid"/stat; } 2>/dev/null || continue
      local nome=${s[1]//[()]/} ticks=$((s[13] + s[14]))
      local rss; rss=$(awk '/^VmRSS/{print $2}' /proc/"$pid"/status 2>/dev/null)
      if [[ -n ${ant[$pid]:-} ]]; then
        awk -v t="$t" -v n="$nome" -v p="$pid" -v d=$((ticks - ${ant[$pid]%:*})) -v ta="${ant[$pid]#*:}" -v hz="$HZ" -v r="${rss:-0}" \
          'BEGIN{printf "%.1f,%s,%s,%.1f,%.1f\n", t, n, p, d/hz/(t-ta)*100, r/1024}'
      fi
      ant[$pid]=$ticks:$t
    done
    sleep 1
  done
}

# Resumo de um teste: débito recebido total, perda e jitter (UDP), a partir dos JSON dos clientes
cat >"$BASE/.analisa.py" <<'EOF'
import json, sys, pathlib
pasta, prefixo, k = pathlib.Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])
bps, env, perdidos, pacotes, jit, ok = 0.0, 0.0, 0, 0, [], 0
for i in range(k):
    try:
        e = json.loads((pasta / f"{prefixo}_{i}.json").read_text())["end"]
    except Exception:
        continue
    if "sum_received" in e and e["sum_received"].get("bits_per_second"):
        bps += e["sum_received"]["bits_per_second"]
    else:
        s = e.get("sum", {}); bps += s.get("bits_per_second", 0) * (1 - s.get("lost_percent", 0) / 100)
    env += (e.get("sum_sent") or e.get("sum") or {}).get("bits_per_second", 0)   # o que o emissor conseguiu enviar
    s = e.get("sum", {})
    if "lost_packets" in s:
        perdidos += s["lost_packets"]; pacotes += s["packets"]; jit.append(s.get("jitter_ms", 0))
    ok += 1
perda = 100 * perdidos / pacotes if pacotes else float("nan")
jitter = sum(jit) / len(jit) if jit else float("nan")
print(f"{bps/1e6:.1f} {perda:.3f} {jitter:.4f} {ok} {env/1e6:.1f}")
EOF
# Resumo de um ping: mediana, percentil 95 e perda
cat >"$BASE/.ping.py" <<'EOF'
import re, sys, statistics as st
txt = open(sys.argv[1]).read()
t = sorted(float(x) for x in re.findall(r"time=([\d.]+)", txt))
m = re.search(r"(\d+) packets transmitted, (\d+) received", txt)
perda = 100 * (1 - int(m.group(2)) / int(m.group(1))) if m and int(m.group(1)) else float("nan")
if t:
    print(f"{st.median(t):.3f} {t[min(len(t) - 1, int(0.95 * len(t)))]:.3f} {perda:.2f}")
else:
    print(f"nan nan {perda:.2f}")
EOF

corrida() {
  local c=$1 C=$BASE/corrida_$1
  mkdir -p "$C/json"
  echo; echo "======================== Corrida $c de $REPETICOES ========================"
  systemctl restart open5gs-smfd open5gs-upfd && sleep 1 && systemctl restart open5gs-amfd
  for _ in $(seq 60); do [[ $(metrica 127.0.0.4 pfcp_peers_active) == 1 ]] && break; sleep 1; done
  local gnb
  for tentativa in 1 2 3 4 5; do
    "$UERANSIM/build/nr-gnb" -c "$CFG/cm-gnb.yaml" >"$C/gnb.log" 2>&1 & gnb=$!
    for _ in $(seq 25); do grep -qE "NG Setup procedure is successful|could not connect|failed" "$C/gnb.log" && break; sleep 0.2; done
    grep -q "NG Setup procedure is successful" "$C/gnb.log" && break
    kill "$gnb" 2>/dev/null; wait "$gnb" 2>/dev/null; sleep 2
  done
  grep -q "NG Setup procedure is successful" "$C/gnb.log" || { echo "O gNB não fez NG Setup"; return 1; }
  PIDS+=("$gnb")
  "$UERANSIM/build/nr-ue" -c "$CFG/cm-ue.yaml" -i "imsi-$PRIMEIRO" -n $((NCARGA + 1)) >"$C/ue.log" 2>&1 & PIDS+=($!)
  for _ in $(seq 120); do [[ $(grep -c "is up in namespace" "$C/ue.log") -ge $((NCARGA + 1)) ]] && break; sleep 0.5; done
  mapfile -t NS < <(grep -o "namespace\[ueransim-[0-9]*-internet-psi1\]" "$C/ue.log" | sed 's/namespace\[//;s/\]//' | sort -u)
  [[ ${#NS[@]} -ge $((NCARGA + 1)) ]] || { echo "Só ${#NS[@]} UEs com interface"; return 1; }
  local PING_NS=${NS[$NCARGA]}
  echo "   $((NCARGA + 1)) UEs ligados; o ping sai de $PING_NS"
  for ((i = 0; i < NCARGA; i++)); do iperf3 -s -B 10.45.0.1 -p $((PORTA0 + i)) >/dev/null 2>&1 & PIDS+=($!); done
  amostrar_processos >"$C/processos.csv" & local AM=$!; PIDS+=("$AM")
  echo "corrida,tipo,ues,taxa_pedida_mbps,sentido,t_ini,t_fim,enviado_mbps,recebido_mbps,perda_pct,jitter_ms,clientes_ok,ping_mediana_ms,ping_p95_ms,ping_perda_pct" >"$C/testes.csv"
  sleep 3

  # um teste: tipo ues taxa sentido duração
  teste() {
    local tipo=$1 k=$2 taxa=$3 sentido=$4 dur=$5 nome="$1_$2_$3_$4"
    local R=(); [[ $sentido == downlink ]] && R=(-R)
    local OPC=(-b 0); [[ $tipo == udp ]] && OPC=(-u -b "$((taxa / k))M" -l 1200)
    local t1; t1=$(agora)
    ip netns exec "$PING_NS" ping -i 0.1 -w $((dur + 1)) 10.45.0.1 >"$C/ping_$nome.txt" 2>&1 & local pp=$!
    if [[ $tipo != repouso ]]; then
      local cl=()
      for ((i = 0; i < k; i++)); do
        ip netns exec "${NS[$i]}" iperf3 -c 10.45.0.1 -p $((PORTA0 + i)) -t "$dur" "${OPC[@]}" "${R[@]}" -J >"$C/json/${nome}_$i.json" 2>&1 & cl+=($!)
      done
      wait "${cl[@]}" 2>/dev/null
    fi
    wait $pp 2>/dev/null
    local t2; t2=$(agora)
    local res=(nan nan nan 0 nan); [[ $tipo != repouso ]] && read -r -a res < <(python3 -I "$BASE/.analisa.py" "$C/json" "$nome" "$k")
    local pg; read -r -a pg < <(python3 -I "$BASE/.ping.py" "$C/ping_$nome.txt")
    echo "$c,$tipo,$k,$taxa,$sentido,$t1,$t2,${res[4]},${res[0]},${res[1]},${res[2]},${res[3]},${pg[0]},${pg[1]},${pg[2]}" >>"$C/testes.csv"
    printf "   %-8s %3s UEs %5s Mbit/s %-8s enviado %7s recebido %7s Mbit/s  perda %6s %%  jitter %7s ms  ping mediana %6s ms p95 %6s ms\n" \
      "$tipo" "$k" "$taxa" "$sentido" "${res[4]}" "${res[0]}" "${res[1]}" "${res[2]}" "${pg[0]}" "${pg[1]}"
    sleep 3
  }

  teste repouso 0 0 - 10
  for k in "${NIVEIS[@]}"; do for s in uplink downlink; do teste tcp "$k" 0 "$s" "$SEGUNDOS"; done; done
  for t in "${TAXAS[@]}"; do for s in uplink downlink; do teste udp "$NUDP" "$t" "$s" "$SEG_UDP"; done; done
  parar
  chown -R "${SUDO_USER:-root}:" "$C" 2>/dev/null
}

{ echo "# Ponto 7, parte C: tipos de tráfego e latência sob carga   $(date '+%Y-%m-%d %H:%M:%S')"
  echo "# $REPETICOES corridas; TCP: ${NIVEIS[*]} UEs, ${SEGUNDOS} s; UDP: ${NUDP} UEs a ${TAXAS[*]} Mbit/s no total, ${SEG_UDP} s, 1200 B; ping de 100 em 100 ms"; } >"$BASE/README.txt"
for ((c = 1; c <= REPETICOES; c++)); do corrida "$c" || { echo "Corrida $c falhou"; break; }; done
rm -f "$BASE/.analisa.py" "$BASE/.ping.py"
echo
echo "Gravado em ${BASE#$PROJ/}/. Estatística: python3 scripts/p07_trafego_estatistica.py ${BASE#$PROJ/}"
echo "Volta a arrancar o gNB e o UE nas abas 1 e 2."
