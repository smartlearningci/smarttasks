# Identificadores devolvidos pelo OpenTofu. Os scripts usam-nos para ligar as fases da instalação.

output "resource_group" {
  value = azurerm_resource_group.smarttasks.name
}

output "acr_name" {
  value = azurerm_container_registry.smarttasks.name
}

# Endereço do registo usado em docker login, tag e push.
output "acr_login_server" {
  value = azurerm_container_registry.smarttasks.login_server
}
