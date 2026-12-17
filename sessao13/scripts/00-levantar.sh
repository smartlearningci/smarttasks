#!/usr/bin/env bash
# Ponto de entrada para criar todo o laboratório, na sequência de dependências.
# Executar dentro de cloud-admin, depois de autenticar e construir a imagem.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${LAB_APPLY:-}" == YES ]] || { echo "Cria recursos cloud com custos potenciais. Revê os planos; confirma LAB_APPLY=YES."; exit 1; }
# Executa cada fase e interrompe no primeiro erro.
for script in 01-preparar 02-local 03-azure 04-migrar-kubernetes 05-aws 06-haproxy; do
    echo "=== $script ==="
    bash "scripts/$script.sh"
done
echo "SmartTasks no browser do PC: http://localhost:8089"
echo "HAProxy original dentro de cloud-admin: http://127.0.0.1:8088"
