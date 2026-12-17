#!/usr/bin/env bash
# Fase 3: cria ACR e BD, publica imagem, prepara utilizador aplicacional e só depois arranca ACA.
source "$(dirname "$0")/common.sh"
require_apply
need_file credentials/lab.env
check_accounts
refresh_client_ip
# Bootstrap propositadamente faseado: ACR/BD antes de publicar imagem e criar a app.
apply_plan "$AZ" azure-base -target=azurerm_container_registry.smarttasks -target=azurerm_postgresql_flexible_server_database.smarttasks -target=azurerm_postgresql_flexible_server_firewall_rule.local -target=azurerm_role_assignment.acr_pull -target=azurerm_postgresql_flexible_server_firewall_rule.aca
# Outputs OpenTofu fornecem FQDN e URL do registry.
host=$(tf "$AZ" output -raw postgres_host)
export TF_VAR_pg_host="$host"
printf 'export TF_VAR_pg_host=%q\n' "$host" > config/pg-host.env
acr=$(tf "$AZ" output -raw acr_name)
server=$(tf "$AZ" output -raw acr_login_server)
# Token temporário para publicar imagem sem ativar conta admin do ACR.
az acr login --name "$acr" --expose-token --query accessToken -o tsv | docker login "$server" -u 00000000-0000-0000-0000-000000000000 --password-stdin
docker tag smarttasks:sessao13 "$server/smarttasks:sessao13"
docker push "$server/smarttasks:sessao13"
docker logout "$server"
# Fornece credenciais ao processo de bootstrap através do ambiente.
export PGHOST="$host" PGUSER=smarttasksadmin PGDATABASE=smarttasks PGPASSWORD="$TF_VAR_pg_admin_password"
export SMARTTASKS_APP_PASSWORD="$TF_VAR_pg_app_password"
# A regra do firewall pode demorar a propagar.
for i in $(seq 1 12); do
  if docker run --rm -i --network host -e PGHOST -e PGUSER -e PGDATABASE -e PGPASSWORD -e SMARTTASKS_APP_PASSWORD --entrypoint python smarttasks:sessao13 - < scripts/bootstrap-postgres.py; then break; fi
  [[ "$i" != 12 ]] || fail "Falha na preparação PostgreSQL."
  sleep 15
done
unset PGHOST PGUSER PGDATABASE PGPASSWORD SMARTTASKS_APP_PASSWORD
# Agora a imagem e a BD existem: concluir a criação integral da ACA.
apply_plan "$AZ" azure-app
wait_http "$(azure_url)/api/tasks"
