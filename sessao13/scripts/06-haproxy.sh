#!/usr/bin/env bash
# Fase 6: gera a configuração do proxy a partir dos endereços reais, copia CA e inicia o contentor.
source "$(dirname "$0")/common.sh"
check_accounts
need_file config/aws-ip.env
azure_host=$(azure_url); azure_host=${azure_host#https://}
validate_ip "$TF_VAR_aws_task_ip"
sed -e "s/__AZURE_HOST__/$azure_host/g" -e "s/__AWS_IP__/$TF_VAR_aws_task_ip/g" haproxy/haproxy.cfg.template > haproxy/haproxy.cfg
docker run --rm --network none --entrypoint cat smarttasks:sessao13 /usr/local/lib/python3.12/site-packages/certifi/cacert.pem > haproxy/ca.pem
chmod 644 haproxy/haproxy.cfg haproxy/ca.pem
docker pull haproxy:3.2-alpine
if docker container inspect smarttasks-haproxy >/dev/null 2>&1; then
  [[ "$(docker inspect --format '{{index .Config.Labels "smarttasks.session13"}}' smarttasks-haproxy)" == "$TF_VAR_acr_name" ]] || fail "HAProxy existente pertence a outro laboratório."
  docker rm -f smarttasks-haproxy
fi
docker create --name smarttasks-haproxy --label "smarttasks.session13=$TF_VAR_acr_name" --network host haproxy:3.2-alpine
docker cp haproxy/haproxy.cfg smarttasks-haproxy:/usr/local/etc/haproxy/haproxy.cfg
docker cp haproxy/ca.pem smarttasks-haproxy:/usr/local/etc/haproxy/ca.pem
docker start smarttasks-haproxy
wait_http "$PROXY/api/tasks"
