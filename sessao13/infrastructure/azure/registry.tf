# ACR: registo privado de imagens Docker. Não é uma plataforma de execução.

resource "azurerm_container_registry" "smarttasks" {
  name                = var.acr_name
  # Referência ao grupo: cria uma dependência implícita.
  resource_group_name = azurerm_resource_group.smarttasks.name
  location            = azurerm_resource_group.smarttasks.location

  # Plano Basic para este laboratório.
  sku           = "Basic"
  # Não usar utilizador admin; a ACA obtém a imagem através de identidade gerida.
  admin_enabled = false

  tags = azurerm_resource_group.smarttasks.tags
}
