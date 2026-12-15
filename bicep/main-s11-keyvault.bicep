// SmartTasks — Sessão 11: referência da credencial do PostgreSQL ao Key Vault. Utilizar somente DEPOIS da migração.
targetScope = 'subscription'
@description('Grupo de recursos do laboratório')
param rgName string = 'rg-smarttasks-s10'
@description('Região do laboratório')
param location string = 'spaincentral'
@secure()
@minLength(12)
param pgPassword string
@description('false antes da publicação Docker; true depois do push ao ACR')
param usarImagemSmartTasks bool = false
@description('Nome do Key Vault existente e testado no NB39')
param kvNome string = 'kvsmarttasks11lab1234'

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: location
}
module smarttasks './recursos-s11-keyvault.bicep' = {
  name: 'recursos-smarttasks-s10'
  scope: rg
  params: {
    location: location
    pgPassword: pgPassword
    usarImagemSmartTasks: usarImagemSmartTasks
    kvNome: kvNome
  }
}
output grupoRecursos string = rg.name
output nomeACR string = smarttasks.outputs.nomeACR
output nomePostgreSQL string = smarttasks.outputs.nomePostgreSQL
output enderecoAplicacao string = smarttasks.outputs.enderecoAplicacao
