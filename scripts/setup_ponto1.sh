#!/usr/bin/env bash
# Passos do ponto 1 que precisam de root. Pode ser corrido várias vezes (não duplica nada).
#   sudo ./scripts/setup_ponto1.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo "$0" "$@"

USER_NAME=${SUDO_USER:-$USER}
PROJ=$(cd "$(dirname "$0")/.." && pwd)

echo "== /etc/iproute2/rt_tables (sem isto o UE dá 'TUN configuration failure')"
if [[ ! -f /etc/iproute2/rt_tables ]]; then
  mkdir -p /etc/iproute2
  cp /usr/share/iproute2/rt_tables /etc/iproute2/rt_tables
  echo "   copiado"
else
  echo "   já existe"
fi

echo "== IP forwarding"
sysctl -qw net.ipv4.ip_forward=1
grep -qs '^net.ipv4.ip_forward *= *1' /etc/sysctl.d/99-open5gs.conf || echo 'net.ipv4.ip_forward=1' >> /etc/sysctl.d/99-open5gs.conf
echo "   ligado (e permanente em /etc/sysctl.d/99-open5gs.conf)"

echo "== NAT para a rede dos UEs (10.45.0.0/16)"
NAT=(POSTROUTING -s 10.45.0.0/16 ! -o ogstun -j MASQUERADE)
if iptables -t nat -C "${NAT[@]}" 2>/dev/null; then
  echo "   regra já existe"
else
  iptables -t nat -A "${NAT[@]}"
  echo "   regra adicionada"
fi
# O Docker pode pôr a política da FORWARD em DROP; deixar passar o tráfego dos UEs
for d in -i -o; do
  iptables -C FORWARD $d ogstun -j ACCEPT 2>/dev/null || iptables -I FORWARD $d ogstun -j ACCEPT
done
echo "   FORWARD aceita tráfego da ogstun"
if command -v netfilter-persistent >/dev/null; then
  netfilter-persistent save >/dev/null 2>&1 && echo "   guardada com netfilter-persistent (sobrevive a reboot)"
else
  echo "   AVISO: a regra perde-se no reboot (sudo apt install iptables-persistent)"
fi

echo "== Funções de 4G paradas"
for s in mme sgwc sgwu hss pcrf; do
  systemctl disable --now open5gs-${s}d >/dev/null 2>&1 || true
done
echo "   mme, sgwc, sgwu, hss, pcrf desativados"

echo "== Pastas de backup do NMS"
mkdir -p /etc/open5gs/backups/config /etc/open5gs/backups/mongodb
chmod 755 /etc/open5gs/backups
echo "   /etc/open5gs/backups/{config,mongodb}"

echo "== Cópia da configuração original do core (passo 2.0)"
if [[ ! -d $PROJ/configs/open5gs/original ]]; then
  mkdir -p "$PROJ/configs/open5gs/original"
  cp /etc/open5gs/*.yaml "$PROJ/configs/open5gs/original/"
  chown -R "$USER_NAME": "$PROJ/configs/open5gs"
  echo "   guardada em configs/open5gs/original"
else
  echo "   já existe em configs/open5gs/original (não foi substituída)"
fi

echo
echo "Feito. Se o UE estava a correr com o erro do TUN, pára-o (Ctrl+C) e volta a arrancá-lo."
echo "Depois: ./scripts/verificar.sh"
