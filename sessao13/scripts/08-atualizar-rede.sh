#!/usr/bin/env bash
# Atualiza o IP público do PC e da task Fargate quando se alteram; reaplica as regras de acesso.
source "$(dirname "$0")/common.sh"
require_apply
check_accounts
refresh_client_ip
discover_aws_ip
apply_plan "$AW" aws-rede
apply_plan "$AZ" azure-rede
wait_http "$(azure_url)/api/tasks"
wait_http "http://$TF_VAR_aws_task_ip:8000/api/tasks"
bash scripts/06-haproxy.sh
