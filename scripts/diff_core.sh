#!/usr/bin/env bash
# Mostra o que mudou na configuração do core, ignorando comentários, aspas e formatação
# (o NMS reescreve os YAML sem comentários, por isso um diff normal mostra tudo como alterado).
#   ./scripts/diff_core.sh                          # original -> configuração atual
#   ./scripts/diff_core.sh <pasta_antes>            # backup do NMS -> configuração atual
#   ./scripts/diff_core.sh <pasta_antes> <pasta_depois>
# Guardar como evidência:  ./scripts/diff_core.sh > evidencias/medicoes/p02_diff_plmn.txt
PROJ=$(cd "$(dirname "$0")/.." && pwd)
exec python3 -I - "${1:-$PROJ/configs/open5gs/original}" "${2:-/etc/open5gs}" <<'PY'
import sys, glob, os, difflib, yaml
a, b = sys.argv[1:]
def norm(f):
    if not os.path.exists(f): return []
    d = yaml.load(open(f), Loader=yaml.BaseLoader)
    return yaml.safe_dump(d, sort_keys=False, allow_unicode=True).replace("'", "").splitlines()
nomes = sorted({os.path.basename(f) for d in (a, b) for f in glob.glob(d + '/*.yaml')})
if not nomes: sys.exit(f"Não há ficheiros .yaml em {a} nem em {b}")
mud = 0
for n in nomes:
    out = list(difflib.unified_diff(norm(f'{a}/{n}'), norm(f'{b}/{n}'), f'antes/{n}', f'depois/{n}', lineterm='', n=3))
    if out: mud += 1; print('\n'.join(out), '\n')
print(f"{mud} ficheiro(s) com diferenças" if mud else "Sem diferenças")
PY
