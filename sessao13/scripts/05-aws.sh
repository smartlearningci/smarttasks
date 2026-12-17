#!/usr/bin/env bash
# Fase 5: cria ECR, publica a imagem, levanta ECS/Fargate e autoriza a task na firewall Azure.
source "$(dirname "$0")/common.sh"
require_apply
check_accounts
need_file config/pg-host.env
refresh_client_ip
# Cria o repositório e cluster antes de publicar a imagem.
apply_plan "$AW" aws-registry -target=aws_ecr_repository.smarttasks -target=aws_ecs_cluster.smarttasks
ecr=$(tf "$AW" output -raw ecr_url)
# Token AWS temporário para docker login no ECR.
aw ecr get-login-password | docker login "${ecr%/*}" --username AWS --password-stdin
docker tag smarttasks:sessao13 "$ecr:sessao13"
docker push "$ecr:sessao13"
docker logout "${ecr%/*}"
# Cria serviço, task, rede, segredo e permissões.
apply_plan "$AW" aws-ecs
aw ecs wait services-stable --cluster smarttasks-s13 --services smarttasks
# A AWS atribui o IP público apenas quando a task está em execução.
discover_aws_ip
# Só agora é conhecido o IP público da task Fargate.
apply_plan "$AZ" azure-aws-firewall
wait_http "http://$TF_VAR_aws_task_ip:8000/api/tasks"
