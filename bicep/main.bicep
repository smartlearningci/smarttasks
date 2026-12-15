// SmartTasks — infraestrutura completa do NB38 + NB39 com Key Vault e Managed Identity.
// DUAS FASES: usarImagemSmartTasks=false (criar cofre, identidade, RBAC); true (imagem final).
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
@description('Nome do Key Vault existente no ensaio; escolher outro nome globalmente unico noutras subscricoes')
param kvNome string = 'kvsmarttasks11lab1234'
@description('true numa instalacao nova; false se Key Vault Secrets User ja foi atribuida manualmente a identidade')
param atribuirLeituraAApp bool = true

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
    kvNome: kvNome
    atribuirLeituraAApp: atribuirLeituraAApp
  }
}
output grupoRecursos string = rg.name
output nomeACR string = smarttasks.outputs.nomeACR
output nomePostgreSQL string = smarttasks.outputs.nomePostgreSQL
output enderecoAplicacao string = smarttasks.outputs.enderecoAplicacao

output nomeContainerApp string = smarttasks.outputs.nomeContainerApp
output nomeKeyVault string = smarttasks.outputs.nomeKeyVault
output nomeSegredoPostgreSQL string = smarttasks.outputs.nomeSegredoPostgreSQL
output tipoSegredoNaApp string = smarttasks.outputs.tipoSegredoNaApp
