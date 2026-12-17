#!/usr/bin/env bash
# Desmontagem: elimina somente os recursos geridos pelos states e marcas locais deste laboratório.
source "$(dirname "$0")/common.sh"
[[ "${1:-}" == --destroy && "${LAB_DESTROY:-}" == YES ]] || fail "ELIMINA todos os dados do laboratório. Revê os planos. Requer LAB_DESTROY=YES e --destroy."
export LAB_APPLY=YES
check_accounts
need_file credentials/lab.env
# Usar exclusivamente os states desta cópia, nunca importar/destruir outros recursos.
for d in "$AW" "$AZ"; do tf "$d" init -input=false; done
for pair in "aws:$AW" "azure:$AZ"; do
  name=${pair%%:*}; dir=${pair#*:}
  if [[ -s "state/$name.tfstate" ]]; then
    apply_plan "$dir" "$name-destroy" -destroy
    echo "State $name após destruição:"
    tf "$dir" state list
  else echo "Sem state $name; não serão eliminados recursos por nome."; fi
done
for name in smarttasks-haproxy smarttasks-haproxy-browser; do
  if docker container inspect "$name" >/dev/null 2>&1; then
    if [[ "$(docker inspect --format '{{index .Config.Labels "smarttasks.session13"}}' "$name")" == "$TF_VAR_acr_name" ]]; then
      docker rm -f "$name"
    else echo "Contentor $name não pertence a este pacote: preservado."; fi
  fi
done
if [[ -f config/owned-cluster ]]; then
  k3d cluster delete "$CLUSTER"
  rm -f config/owned-cluster
fi
rm -f config/pg-host.env config/aws-ip.env config/client-ip.env haproxy/haproxy.cfg haproxy/haproxy-browser.cfg haproxy/ca.pem
echo "Estado Azure (false esperado após destruição completa):"
az group exists --name rg-smarttasks-s13
echo "Clusters ECS na região (verificar ausência de smarttasks-s13):"
aw ecs list-clusters
echo "Imagens locais, credenciais, configurações e state preservados; não foi feito docker prune."
