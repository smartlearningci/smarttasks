#!/usr/bin/env bash
# Fase 6: dois acessos ao mesmo conjunto de backends (host e browser Docker Desktop).
source "$(dirname "$0")/common.sh"
check_accounts
need_file config/aws-ip.env
azure_host=$(azure_url); azure_host=${azure_host#https://}
validate_ip "$TF_VAR_aws_task_ip"
docker network inspect "k3d-$CLUSTER" >/dev/null
# Verificar os dois nomes antes de tocar num contentor existente.
for name in smarttasks-haproxy smarttasks-haproxy-browser; do
  if docker container inspect "$name" >/dev/null 2>&1; then
    [[ "$(docker inspect --format '{{index .Config.Labels "smarttasks.session13"}}' "$name")" == "$TF_VAR_acr_name" ]] || fail "Contentor $name não pertence a este pacote; preservar."
  fi
done
sed -e "s/__AZURE_HOST__/$azure_host/g" -e "s/__AWS_IP__/$TF_VAR_aws_task_ip/g" haproxy/haproxy.cfg.template > haproxy/haproxy.cfg
# Em bridge, localhost do contentor não é o host; usar o load balancer k3d por DNS.
sed -e 's/bind 127.0.0.1:8088/bind 0.0.0.0:8088/' \
    -e "s/server kubernetes 127.0.0.1:8081/server kubernetes k3d-$CLUSTER-serverlb:80/" \
    haproxy/haproxy.cfg > haproxy/haproxy-browser.cfg
docker run --rm --network none --entrypoint cat smarttasks:sessao13 /usr/local/lib/python3.12/site-packages/certifi/cacert.pem > haproxy/ca.pem
chmod 644 haproxy/haproxy.cfg haproxy/haproxy-browser.cfg haproxy/ca.pem
docker pull haproxy:3.2-alpine
start_proxy() {
  local name="$1" cfg="$2"; shift 2
  if docker container inspect "$name" >/dev/null 2>&1; then docker rm -f "$name"; fi
  docker create --name "$name" --label "smarttasks.session13=$TF_VAR_acr_name" "$@" haproxy:3.2-alpine
  docker cp "$cfg" "$name:/usr/local/etc/haproxy/haproxy.cfg"
  docker cp haproxy/ca.pem "$name:/usr/local/etc/haproxy/ca.pem"
  docker start "$name"
}
start_proxy smarttasks-haproxy haproxy/haproxy.cfg --network host
wait_http "$PROXY/api/tasks"
start_proxy smarttasks-haproxy-browser haproxy/haproxy-browser.cfg --network "k3d-$CLUSTER" -p 127.0.0.1:8089:8088
# Validar o listener de dentro do segundo proxy; confirmar a porta publicada no PC.
for ((i=1;i<=36;i++)); do
  if docker exec smarttasks-haproxy-browser wget -q -T 12 -O /dev/null http://127.0.0.1:8088/api/tasks; then
    docker port smarttasks-haproxy-browser
    echo "Browser do PC: http://localhost:8089"; exit 0
  fi
  sleep 10
done
fail "Proxy do browser sem resposta; consulta docker logs smarttasks-haproxy-browser."
