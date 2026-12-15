// SmartTasks — infraestrutura da Sessão 10, reutilizada nas Sessões 11 (NB38/NB39)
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

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: location
}
module smarttasks './recursos.bicep' = {
  name: 'recursos-smarttasks-s10'
  scope: rg
  params: {
    location: location
    pgPassword: pgPassword
    usarImagemSmartTasks: usarImagemSmartTasks
  }
}
output grupoRecursos string = rg.name
output nomeACR string = smarttasks.outputs.nomeACR
output nomePostgreSQL string = smarttasks.outputs.nomePostgreSQL
output enderecoAplicacao string = smarttasks.outputs.enderecoAplicacao
