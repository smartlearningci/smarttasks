#!/usr/bin/env bash
# Validação ponta a ponta: dados comuns, round-robin, falha Kubernetes e reposição da réplica.
source "$(dirname "$0")/common.sh"
check_accounts
need_file config/aws-ip.env
azu=$(azure_url)
aws_url="http://$TF_VAR_aws_task_ip:8000"
for url in "$API_LOCAL" "$azu" "$aws_url"; do
  echo "=== $url ==="; curl -fsS --max-time 30 "$url/api/tasks" | jq .
done
# Uma tarefa nova deve ser vista nos três ambientes.
title="Teste MultiCloud $(date -u +%Y%m%dT%H%M%SZ)"
id=$(jq -n --arg t "$title" '{title:$t,description:"Criada no Kubernetes; dados comuns aos três ambientes"}' | curl -fsS --max-time 30 -X POST -H 'Content-Type: application/json' --data-binary @- "$API_LOCAL/api/tasks" | jq -er '.id')
for url in "$API_LOCAL" "$azu" "$aws_url"; do
  curl -fsS --max-time 30 "$url/api/tasks" | jq -e --argjson id "$id" 'any(.[]; .id == $id)'
done
backends() {
  local n="$1" i
  for ((i=1;i<=n;i++)); do
    curl -fsS --max-time 30 -D - -o /dev/null "$PROXY/api/tasks" | tr -d '\r' | awk 'tolower($1)=="x-smarttasks-backend:" {print $2}'
  done
}
echo "=== Round-robin ==="
result=$(backends 9)
printf '%s\n' "$result" | sort | uniq -c
for b in kubernetes azure aws; do grep -qx "$b" <<<"$result" || fail "Backend $b não respondeu."; done
echo "=== Failover: simular falha Kubernetes ==="
[[ -f config/owned-cluster ]] || fail "Cluster não pertence a este pacote."
restore() { k -n smarttasks scale deployment/smarttasks --replicas=1; }
trap restore EXIT
k -n smarttasks scale deployment/smarttasks --replicas=0
sleep 30
result=$(backends 6)
printf '%s\n' "$result" | sort | uniq -c
[[ "$(wc -l <<<"$result")" == 6 ]] || fail "Nem todos os pedidos têm cabeçalho esperado."
! grep -qx kubernetes <<<"$result" || fail "Kubernetes ainda recebe tráfego."
for b in azure aws; do grep -qx "$b" <<<"$result" || fail "Falta $b."; done
restore; trap - EXIT
k -n smarttasks rollout status deployment/smarttasks --timeout=180s
echo "Kubernetes reposto. Teste concluído."
