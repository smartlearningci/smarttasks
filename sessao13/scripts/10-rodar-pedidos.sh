#!/usr/bin/env bash
# Demonstração somente de leitura: envia GET /api/tasks e contabiliza o backend real retornado pelo HAProxy.
# Apenas consulta a aplicação e apresenta o backend de cada pedido.
set -euo pipefail
N="${1:-9}"
# Dentro do cloud-admin, padrão 8088; no PC usar PROXY_URL=http://127.0.0.1:8089.
PROXY_URL="${PROXY_URL:-http://127.0.0.1:8088}"
[[ "$N" =~ ^[1-9][0-9]?$ ]] || { echo "Usar entre 1 e 99 pedidos."; exit 1; }
declare -A counts=([azure]=0 [aws]=0 [kubernetes]=0)
printf '%-8s %-15s\n' "PEDIDO" "BACKEND"
for ((i=1;i<=N;i++)); do
    b=$(curl -fsS --max-time 30 -D - -o /dev/null "$PROXY_URL/api/tasks" | tr -d '\r' | awk 'tolower($1)=="x-smarttasks-backend:" {print tolower($2)}')
    case "$b" in azure|aws|kubernetes) ;; *) echo "Backend inesperado: $b" >&2; exit 1;; esac
    printf '%-8s %-15s\n' "$i" "$b"
    counts[$b]=$((counts[$b]+1))
done
printf '\n%-15s %s\n' "BACKEND" "PEDIDOS"
for b in kubernetes azure aws; do printf '%-15s %s\n' "$b" "${counts[$b]}"; done
