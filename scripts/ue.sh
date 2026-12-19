#!/usr/bin/env bash
# Corre um comando "dentro" do UE (no network namespace criado pelo UERANSIM com useNamespace: true).
#   ./scripts/ue.sh ping -c 5 8.8.8.8
#   ./scripts/ue.sh ip addr
# Com vários UEs/sessões:  UE_NS=<nome> ./scripts/ue.sh ...   (nomes: ls /run/netns)
#   ou pelo fim do IMSI:   UE=11 ./scripts/ue.sh ping 8.8.8.8   (UE11 do ponto 4)
NS=${UE_NS:-$(ls /run/netns 2>/dev/null | grep "^ueransim-.*${UE:-}-" | head -n 1)}
[[ -n $NS ]] || { echo "Não há nenhum UE ligado (nenhum namespace ueransim-* em /run/netns)" >&2; exit 1; }
[[ $# -gt 0 ]] || { echo "uso: $0 <comando>   (namespace atual: $NS)" >&2; exit 1; }
exec sudo ip netns exec "$NS" "$@"
