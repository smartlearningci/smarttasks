#!/usr/bin/env bash
# Fase 1: valida contas, cria configuração privada, confirma imagem e inicializa os dois providers.
source "$(dirname "$0")/common.sh"
# Executar depois de az login --use-device-code e aws login --remote --region eu-north-1.
docker info >/dev/null
tofu version; az version; aws --version; kubectl version --client; k3d version
# Perfil OpenTofu obtém credenciais temporárias da autenticação AWS CLI.
aws configure set credential_process 'aws configure export-credentials --profile default --format process' --profile "$PROFILE"
aws configure set region eu-north-1 --profile "$PROFILE"
az_id=$(az account show --query id -o tsv)
aws_id=$(aw sts get-caller-identity --query Account --output text)
[[ -n "$az_id" && -n "$aws_id" ]] || fail "Autenticação em falta."
if [[ -f config/accounts.env ]]; then check_accounts; else
  printf 'export LAB_AZURE_ID=%q\nexport LAB_AWS_ID=%q\n' "$az_id" "$aws_id" > config/accounts.env
fi
export ARM_SUBSCRIPTION_ID="$az_id"
az account show --query '{Nome:name,Estado:state}' -o table
aw sts get-caller-identity --query Account --output text
# Gera valores aleatórios apenas no primeiro arranque; preserva-os nos ensaios seguintes.
if [[ ! -s credentials/lab.env ]]; then
  python3 - <<'PY' > credentials/lab.env
import secrets
for var in ["TF_VAR_pg_admin_password","TF_VAR_pg_app_password","LOCAL_PG_PASSWORD"]:
    print(f"export {var}={secrets.token_hex(32)}")
print("export TF_VAR_acr_name=acrsmarttasks"+secrets.token_hex(6))
PY
fi
source credentials/lab.env
if ! docker image inspect smarttasks:sessao13 >/dev/null 2>&1; then
  if [[ -n "${SMARTTASKS_SOURCE_IMAGE:-}" ]]; then
    docker tag "$SMARTTASKS_SOURCE_IMAGE" smarttasks:sessao13
  else fail "Falta a imagem SmartTasks testada: importa o TAR ou define SMARTTASKS_SOURCE_IMAGE."
  fi
fi
[[ "$(docker image inspect smarttasks:sessao13 --format '{{.Architecture}}')" == amd64 ]] || fail "A imagem tem de ser linux/amd64."
docker run --rm --network none --entrypoint python smarttasks:sessao13 -c 'import certifi, psycopg; from app.db import connect; print(certifi.where())'
refresh_client_ip
# Regista os namespaces Azure que o provider não regista automaticamente.
for p in Microsoft.App Microsoft.ContainerRegistry Microsoft.OperationalInsights Microsoft.DBforPostgreSQL Microsoft.Network Microsoft.ManagedIdentity; do
  az provider register --namespace "$p" --wait
done
tf "$AZ" init -input=false
tf "$AW" init -input=false
tf "$AZ" validate
tf "$AW" validate
echo "Preparação concluída."
