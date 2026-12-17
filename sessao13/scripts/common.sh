#!/usr/bin/env bash
# Biblioteca partilhada: caminhos, verificação de contas, execução OpenTofu e estado de rede.
# Carregar apenas dentro de cloud-admin. Nunca usar set -x (segredos).
set -euo pipefail
# Ficheiros com segredos e states ficam acessíveis apenas ao utilizador local.
umask 077
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT="$PWD"
mkdir -p credentials state config images
AZ="$ROOT/infrastructure/azure"
AW="$ROOT/infrastructure/aws"
PROFILE=smarttasks-tofu
CLUSTER=smarttasks-local
KUBE_CONTEXT=k3d-smarttasks-local
API_LOCAL=http://127.0.0.1:8081
PROXY=http://127.0.0.1:8088
fail() { echo "ERRO: $*" >&2; exit 1; }
need_file() { [[ -s "$1" ]] || fail "Falta $1. Executa a fase anterior."; }
# Carregar a configuração privada já criada, sem imprimir passwords.
if [[ -f credentials/lab.env ]]; then source credentials/lab.env; fi
if [[ -f config/pg-host.env ]]; then source config/pg-host.env; fi
if [[ -f config/aws-ip.env ]]; then source config/aws-ip.env; fi
if [[ -f config/client-ip.env ]]; then source config/client-ip.env; fi
if [[ -f config/accounts.env ]]; then source config/accounts.env; fi
export TF_VAR_pg_host="${TF_VAR_pg_host:-not-configured.invalid}"
export TF_VAR_pg_client_ip="${TF_VAR_pg_client_ip:-127.0.0.1}"
if [[ -n "${TF_VAR_aws_task_ip:-}" ]]; then export TF_VAR_aws_task_ip; else unset TF_VAR_aws_task_ip; fi
tf() { local dir="$1"; shift; tofu -chdir="$dir" "$@"; }
aw() { aws --profile "$PROFILE" --region eu-north-1 --no-cli-pager "$@"; }
k() { kubectl --context="$KUBE_CONTEXT" "$@"; }
require_apply() { [[ "${LAB_APPLY:-}" == YES ]] || fail "Operação cria/altera recursos e pode ter custos. Define LAB_APPLY=YES após revisão."; }
validate_ip() { python3 -c 'import ipaddress,sys; assert ipaddress.ip_address(sys.argv[1]).version==4' "$1"; }
refresh_client_ip() {
  local ip
  ip=$(curl -4fsS --max-time 20 https://api.ipify.org)
  validate_ip "$ip"
  export TF_VAR_pg_client_ip="$ip"
  printf 'export TF_VAR_pg_client_ip=%q\n' "$ip" > config/client-ip.env
  echo "IPv4 público atual: $ip"
}
# Evita aplicar alterações em contas diferentes das registadas na preparação.
check_accounts() {
  need_file config/accounts.env
  local az_id aws_id
  az_id=$(az account show --query id -o tsv)
  aws_id=$(aw sts get-caller-identity --query Account --output text)
  [[ "$az_id" == "$LAB_AZURE_ID" && "$aws_id" == "$LAB_AWS_ID" ]] || fail "Conta diferente daquela registada no laboratório."
  export ARM_SUBSCRIPTION_ID="$az_id"
}
# Cria um plano novo, aplica-o e remove o ficheiro de plano que pode conter segredos.
apply_plan() {
  local dir="$1" label="$2"; shift 2
  require_apply
  tf "$dir" plan -input=false -out="$ROOT/state/$label.tfplan" "$@"
  tf "$dir" apply -input=false "$ROOT/state/$label.tfplan"
  rm -f "$ROOT/state/$label.tfplan"
}
wait_http() {
  local url="$1" i
  for ((i=1;i<=36;i++)); do
    if curl -fsS --max-time 12 "$url" >/dev/null 2>&1; then echo "OK $url"; return 0; fi
    sleep 10
  done
  fail "Sem resposta de $url. Consulta os logs e confirma os IPs."
}
# Consulta o ECS e a interface de rede para obter o endereço da task atual.
discover_aws_ip() {
  local task eni ip
  task=$(aw ecs list-tasks --cluster smarttasks-s13 --service-name smarttasks --desired-status RUNNING --query 'taskArns[0]' --output text)
  [[ "$task" != None && -n "$task" ]] || fail "Não existe task ECS em execução."
  eni=$(aw ecs describe-tasks --cluster smarttasks-s13 --tasks "$task" --output json | jq -er '.tasks[0].attachments[].details[] | select(.name=="networkInterfaceId") | .value')
  ip=$(aw ec2 describe-network-interfaces --network-interface-ids "$eni" --query 'NetworkInterfaces[0].Association.PublicIp' --output text)
  validate_ip "$ip"
  export TF_VAR_aws_task_ip="$ip"
  printf 'export TF_VAR_aws_task_ip=%q\n' "$ip" > config/aws-ip.env
  echo "IPv4 da task AWS: $ip"
}
azure_url() {
  local domain
  domain=$(az containerapp show -g rg-smarttasks-s13 -n ca-smarttasks-s13 --query properties.configuration.ingress.fqdn -o tsv)
  [[ -n "$domain" && "$domain" != null ]] || fail "Azure Container App sem FQDN."
  printf 'https://%s\n' "$domain"
}
