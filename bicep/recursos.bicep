// SmartTasks — infraestrutura completa com Azure Key Vault e referencia ao segredo PostgreSQL.
targetScope = 'resourceGroup'
@description('Região dos recursos')
param location string = 'spaincentral'
@secure()
@minLength(12)
@description('Introduzir no terminal; nunca guardar no GitHub.')
param pgPassword string
@description('Usar true apenas após publicar smarttasks:base no ACR')
param usarImagemSmartTasks bool = false
@description('Nome globalmente unico do Key Vault')
param kvNome string
@description('Desativar se a mesma identidade ja tiver role Key Vault Secrets User no mesmo cofre')
param atribuirLeituraAApp bool = true

var sufixo = take(uniqueString(subscription().id), 7)
var rgTag = 's10'
var lawName = 'law-smarttasks-${rgTag}'
var insightsName = 'appi-smarttasks-${rgTag}'
var envName = 'env-smarttasks-${rgTag}'
var appName = 'smarttasks-${rgTag}'
var pgName = 'pg-smarttasks-${rgTag}-${sufixo}'
var acrName = 'acrsms10${sufixo}'
var nomeSegredo = 'smarttasks-pg-password'
var roleSecretsUserId = '4633458b-17de-408a-b874-0445c86b69e6'

resource law 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: lawName
  location: location
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
  }
}

resource insights 'Microsoft.Insights/components@2020-02-02' = {
  name: insightsName
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: law.id
  }
}

resource pg 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' = {
  name: pgName
  location: location
  sku: {
    name: 'Standard_B1ms'
    tier: 'Burstable'
  }
  properties: {
    administratorLogin: 'smarttasksadmin'
    administratorLoginPassword: pgPassword
    version: '16'
    backup: {
      backupRetentionDays: 7
      geoRedundantBackup: 'Disabled'
    }
    storage: { storageSizeGB: 32 }
    network: { publicNetworkAccess: 'Enabled' }
  }
}

resource db 'Microsoft.DBforPostgreSQL/flexibleServers/databases@2024-08-01' = {
  name: 'smarttasks'
  parent: pg
  properties: {
    charset: 'UTF8'
    collation: 'en_US.utf8'
  }
}

// Apenas em laboratório: a regra 0.0.0.0 permite tráfego de serviços Azure,
// incluindo serviços fora da subscrição; não usar em produção.
resource pgFirewall 'Microsoft.DBforPostgreSQL/flexibleServers/firewallRules@2022-12-01' = {
  name: 'azure-servicos-laboratorio'
  parent: pg
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

resource env 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: envName
  location: location
  properties: {
    appLogsConfiguration: { destination: 'azure-monitor' }
  }
}

resource logs 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 's10-logs-plataforma'
  scope: env
  properties: {
    workspaceId: law.id
    logs: [
      { category: 'ContainerAppConsoleLogs', enabled: true }
      { category: 'ContainerAppSystemLogs', enabled: true }
    ]
  }
}

resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: acrName
  location: location
  sku: { name: 'Basic' }
  properties: { adminUserEnabled: true }
}


resource vault 'Microsoft.KeyVault/vaults@2025-05-01' = {
  name: kvNome
  location: location
  properties: {
    tenantId: tenant().tenantId
    sku: { family: 'A', name: 'standard' }
    enableRbacAuthorization: true
    publicNetworkAccess: 'Enabled'
  }
}

// O mesmo parametro @secure() inicializa PostgreSQL e o segredo do cofre.
// Nunca introduzir a password num ficheiro versionado.
resource senhaPostgreSQL 'Microsoft.KeyVault/vaults/secrets@2025-05-01' = {
  parent: vault
  name: nomeSegredo
  properties: {
    value: pgPassword
    contentType: 'text/plain'
  }
}

resource app 'Microsoft.App/containerApps@2025-01-01' = {
  name: appName
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    environmentId: env.id
    configuration: {
      activeRevisionsMode: 'Multiple'
      ingress: {
        external: true
        targetPort: usarImagemSmartTasks ? 8000 : 80
        transport: 'auto'
        traffic: [
          { latestRevision: true, weight: 100 }
        ]
      }
      secrets: usarImagemSmartTasks ? [
        {
          name: 'pgpassword-kv'
          keyVaultUrl: 'https://${kvNome}.vault.azure.net/secrets/${nomeSegredo}'
          identity: 'system'
        }
        { name: 'acrpassword', value: acr.listCredentials().passwords[0].value }
      ] : [
        { name: 'acrpassword', value: acr.listCredentials().passwords[0].value }
      ]
      registries: [
        {
          server: '${acr.name}.azurecr.io'
          username: acr.name
          passwordSecretRef: 'acrpassword'
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'smarttasks'
          image: usarImagemSmartTasks
            ? '${acr.name}.azurecr.io/smarttasks:base'
            : 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: usarImagemSmartTasks ? [
            { name: 'PGHOST', value: '${pg.name}.postgres.database.azure.com' }
            { name: 'PGPORT', value: '5432' }
            { name: 'PGDATABASE', value: 'smarttasks' }
            { name: 'PGUSER', value: 'smarttasksadmin' }
            { name: 'PGPASSWORD', secretRef: 'pgpassword-kv' }
            { name: 'PGSSLMODE', value: 'require' }
            { name: 'APP_ENV', value: 'LAB' }
            { name: 'OTEL_SERVICE_NAME', value: 'smarttasks' }
          ] : []
        }
      ]
      scale: { minReplicas: 1, maxReplicas: 1 }
    }
  }
  dependsOn: [pgFirewall, db, senhaPostgreSQL]
}


 // A atribuicao e feita na FASE 1, depois da Container App provisoria obter identidade.
 // Em instalacoes onde ja foi atribuida manualmente, usar atribuirLeituraAApp=false.
resource permitirLerSegredo 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (atribuirLeituraAApp) {
  name: guid(vault.id, app.id, roleSecretsUserId)
  scope: vault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleSecretsUserId)
    principalId: app.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

output grupoRecursos string = resourceGroup().name
output regiao string = location
output nomeACR string = acr.name
output nomePostgreSQL string = pg.name
output nomeContainerApp string = app.name
output nomeAmbiente string = env.name
output nomeInsights string = insights.name
output nomeLogAnalytics string = law.name
output enderecoAplicacao string = 'https://${app.properties.configuration.ingress.fqdn}'
output imagemSmartTasksAtiva bool = usarImagemSmartTasks

output nomeKeyVault string = vault.name
output nomeSegredoPostgreSQL string = senhaPostgreSQL.name
output tipoSegredoNaApp string = usarImagemSmartTasks ? 'Referencia Key Vault: pgpassword-kv' : 'Imagem provisoria sem PGPASSWORD'
