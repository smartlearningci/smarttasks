#!/usr/bin/env bash
# Fase 4: redireciona SmartTasks local para o PostgreSQL Azure, sem copiar os dados antigos.
source "$(dirname "$0")/common.sh"
need_file config/pg-host.env
[[ -f config/owned-cluster ]] || fail "Cluster não pertence a este pacote."
printf 'PGPASSWORD=%s\n' "$TF_VAR_pg_app_password" > credentials/postgres-azure-app.env
k -n smarttasks create secret generic postgres-azure-secret --from-env-file=credentials/postgres-azure-app.env --dry-run=client -o yaml | k apply --server-side -f -
sed "s/__PG_HOST__/$TF_VAR_pg_host/g" kubernetes/smarttasks-azure-db.yaml | k apply -f -
k -n smarttasks rollout status deployment/smarttasks --timeout=180s
wait_http "$API_LOCAL/api/tasks"
k -n smarttasks exec deployment/smarttasks -- python -c 'from app.db import connect; c=connect(); print(c.execute("SELECT current_database(), current_user").fetchone()); print(c.execute("SELECT ssl, version FROM pg_stat_ssl WHERE pid=pg_backend_pid()").fetchone()); c.close()'
