# SmartTasks — infraestrutura Bicep para NB38 e NB39

Este diretório contém a infraestrutura do SmartTasks. **`main.bicep` e `recursos.bicep` são os ficheiros atuais.** Os ficheiros com `s11-` no nome são variantes anteriores e não devem ser usados para reconstruir o laboratório.

## O que muda face ao NB38 inicial?

O Bicep cria o **Key Vault**, grava nele a palavra-passe REAL do PostgreSQL como segredo `smarttasks-pg-password` (por parâmetro `@secure()`), ativa a **Managed Identity** da Container App e atribui-lhe **Key Vault Secrets User** no âmbito do cofre. A variável `PGPASSWORD` passa a usar `pgpassword-kv`, que aponta ao segredo do cofre. O código FastAPI não muda.

A aplicação de exemplo temporária da fase 1 não utiliza `PGPASSWORD`.

## Instalação nova — duas fases

1. Confirmar a subscrição Azure, o nome do grupo de recursos, a região `spaincentral` e um nome globalmente único para o Key Vault. **Nunca colocar a palavra-passe em ficheiros do GitHub.**
2. Executar `az bicep build --file bicep/main.bicep`.
3. Implementar `main.bicep` com `usarImagemSmartTasks=false`: cria grupo, PostgreSQL, ACR, Container Apps Environment, Container App temporária, observabilidade, Key Vault, segredo e RBAC.
4. Construir e publicar a imagem Docker `smarttasks:base` no ACR, como no NB38.
5. Confirmar, no Portal, que a Managed Identity tem **Key Vault Secrets User** no cofre.
6. Implementar outra vez o mesmo `main.bicep` com `usarImagemSmartTasks=true`, usando **a mesma palavra-passe** e os **mesmos nomes**.
7. No Portal: **Container Apps → smarttasks-s10 → Segredos**: verificar que `pgpassword-kv` é uma **Referência ao Key Vault**. Testar `/health` e `/api/tasks`.

Exemplo de comandos para a Fase 1 no terminal Linux:

```bash
az login
az account show --query "{Subscricao:name,Id:id}" -o table
az account set --subscription "ID_CORRETO"
export RG="rg-smarttasks-s10"
export LOCATION="spaincentral"
export KV="kvsmarttasks11lab1234"
read -r -s -p "Palavra-passe REAL PostgreSQL: " PG_PASS; echo
az bicep build --file bicep/main.bicep

az deployment sub create --location "$LOCATION" --template-file bicep/main.bicep \
  --parameters rgName="$RG" location="$LOCATION" kvNome="$KV" \
    pgPassword="$PG_PASS" usarImagemSmartTasks=false atribuirLeituraAApp=true \
  --output table
```

Publicar imagem:

```bash
ACR=$(az acr list -g "$RG" --query '[0].name' -o tsv)
docker build -t "${ACR}.azurecr.io/smarttasks:base" .
az acr login --name "$ACR"
docker push "${ACR}.azurecr.io/smarttasks:base"
```

Fase 2:

```bash
az deployment sub create --location "$LOCATION" --template-file bicep/main.bicep \
  --parameters rgName="$RG" location="$LOCATION" kvNome="$KV" \
    pgPassword="$PG_PASS" usarImagemSmartTasks=true atribuirLeituraAApp=true \
  --output table

APP_URL="https://$(az containerapp show -g "$RG" -n smarttasks-s10 --query properties.configuration.ingress.fqdn -o tsv)"
curl -i "$APP_URL/health"
curl -i "$APP_URL/api/tasks"
unset PG_PASS
```

## Muito importante para o ensaio já realizado

**Não voltar a executar `usarImagemSmartTasks=false` sobre o SmartTasks ativo.** Substituiria a imagem da aplicação por uma imagem provisória e poderia alterar o encaminhamento de tráfego. O NB39 foi realizado pelo Portal e já tem as referências configuradas.

No cofre `kvsmarttasks11lab1234` foi atribuída manualmente a função **Key Vault Secrets User** à identidade `smarttasks-s10`. Se alguma vez se atualizar **esta mesma** infraestrutura com o novo Bicep, indicar `atribuirLeituraAApp=false` para não criar uma atribuição duplicada. Fazer primeiro um `az deployment sub what-if` e rever o resultado.

O novo Bicep mantém opções didáticas da Sessão 10 (firewall PostgreSQL permissiva e ACR com credenciais administrativas), **não apropriadas para produção**. A rotação da senha PostgreSQL exige coordenar a base de dados e o Key Vault.

O parâmetro `@secure()` protege a representação no template, mas a utilização de argumentos CLI com palavras-passe pode expor temporariamente o valor a processos locais. Em produção usar mecanismos de entrega de segredos seguros na pipeline.

## Verificação do papel da identidade no cofre

```bash
PRINCIPAL_ID=$(az containerapp show -g "$RG" -n smarttasks-s10 --query identity.principalId -o tsv)
KV_ID=$(az keyvault show -n "$KV" --query id -o tsv)
az role assignment list --assignee "$PRINCIPAL_ID" --scope "$KV_ID" \
  --query '[].{Funcao:roleDefinitionName,Ambito:scope}' -o table
```
