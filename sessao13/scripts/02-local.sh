#!/usr/bin/env bash
# Fase 2: cria o cluster k3d, importa imagens e instala a aplicação com BD local.
source "$(dirname "$0")/common.sh"
need_file credentials/lab.env
# Não adotar um cluster de outro projeto.
if k3d cluster list -o json | jq -e --arg c "$CLUSTER" '.[] | select(.name==$c)' >/dev/null; then
  [[ -f config/owned-cluster ]] || fail "Já existe um cluster $CLUSTER não criado por este pacote."
else
  touch config/owned-cluster
  k3d cluster create "$CLUSTER" --servers 1 --agents 1 --api-port 127.0.0.1:6550 -p '8081:80@loadbalancer' --wait
fi
k get nodes
# Obter variante Linux amd64 da imagem PostgreSQL.
docker pull --platform linux/amd64 postgres:16
docker image save --platform linux/amd64 -o images/postgres16-amd64.tar postgres:16
k3d image import "$ROOT/images/postgres16-amd64.tar" -c "$CLUSTER"
k3d image import smarttasks:sessao13 -c "$CLUSTER"
for node in "k3d-$CLUSTER-server-0" "k3d-$CLUSTER-agent-0"; do
  docker exec "$node" crictl images | grep -E 'postgres|smarttasks'
done
k create namespace smarttasks --dry-run=client -o yaml | k apply -f -
printf 'PGPASSWORD=%s\n' "$LOCAL_PG_PASSWORD" > credentials/postgres-local.env
k -n smarttasks create secret generic postgres-secret --from-env-file=credentials/postgres-local.env --dry-run=client -o yaml | k apply --server-side -f -
# Primeiro PostgreSQL e volume; depois SmartTasks e Ingress.
k apply -f kubernetes/postgres.yaml
k -n smarttasks rollout status deployment/postgres --timeout=300s
k apply -f kubernetes/smarttasks.yaml
k apply -f kubernetes/ingress.yaml
k -n smarttasks rollout status deployment/smarttasks --timeout=180s
wait_http "$API_LOCAL/api/tasks"
k -n smarttasks get pods,pvc,svc,ingress
