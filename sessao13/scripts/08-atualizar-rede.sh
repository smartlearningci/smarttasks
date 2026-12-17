#!/usr/bin/env bash
# Recuperação após mudança de IP público do PC ou da task Fargate.
# Executar exclusivamente na instalação criada por este pacote.
source "$(dirname "$0")/common.sh"
require_apply
check_accounts
need_file credentials/lab.env
need_file config/pg-host.env
# Preflight: evitar alterações cloud se algum dos proxies tiver outro proprietário.
for name in smarttasks-haproxy smarttasks-haproxy-browser; do
  if docker container inspect "$name" >/dev/null 2>&1; then
    [[ "$(docker inspect --format '{{index .Config.Labels "smarttasks.session13"}}' "$name")" == "$TF_VAR_acr_name" ]] || fail "Contentor $name pertence a outra instalação."
  fi
done
# Só aplicar alterações in-place às regras de rede previstas; abortar se houver outras diferenças.
network_plan() {
  local dir="$1" label="$2" allowed="$3" plan="$ROOT/state/$2.tfplan"
  tf "$dir" plan -input=false -out="$plan"
  if ! tf "$dir" show -json "$plan" | jq -e --argjson allowed "$allowed" '
    all(.resource_changes[]?;
      .change.actions == ["no-op"] or .change.actions == ["read"] or
      (.change.actions == ["update"] and (.address as $a | $allowed | index($a) != null)))
  ' >/dev/null; then
    rm -f "$plan"
    fail "Plano inclui alterações não previstas ou substituições. Rever o plano sem aplicar."
  fi
  tf "$dir" apply -input=false "$plan"
  rm -f "$plan"
}
refresh_client_ip
network_plan "$AW" aws-rede '["aws_security_group.smarttasks"]'
aw ecs wait services-stable --cluster smarttasks-s13 --services smarttasks
# Consultar o endereço depois de estabilizar o serviço.
discover_aws_ip
network_plan "$AZ" azure-rede '["azurerm_container_app.smarttasks","azurerm_postgresql_flexible_server_firewall_rule.local","azurerm_postgresql_flexible_server_firewall_rule.aws[0]"]'
wait_http "$API_LOCAL/api/tasks"
wait_http "$(azure_url)/api/tasks"
wait_http "http://$TF_VAR_aws_task_ip:8000/api/tasks"
bash scripts/06-haproxy.sh
echo "Rede atualizada; testar os três backends em http://localhost:8089 no PC."
