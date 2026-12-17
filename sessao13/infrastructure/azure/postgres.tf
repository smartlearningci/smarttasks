# PostgreSQL Flexible Server é a única base de dados comum aos três ambientes.

# Password do administrador fornecida localmente; o state pode conter dados sensíveis.
variable "pg_admin_password" {
  type      = string
  sensitive = true
}

# IPv4 público do PC utilizado na firewall.
variable "pg_client_ip" {
  type = string

  # Valida a sintaxe do IPv4 antes de criar a regra.
  validation {
    condition     = can(cidrnetmask("${var.pg_client_ip}/32"))
    error_message = "É necessário fornecer um IPv4 válido."
  }
}

# Servidor gerido, PostgreSQL 16 em SKU Burstable; não requer VM própria.
resource "azurerm_postgresql_flexible_server" "smarttasks" {
  name                = "pg-${var.acr_name}"
  resource_group_name = azurerm_resource_group.smarttasks.name
  location            = azurerm_resource_group.smarttasks.location

  # Versão PostgreSQL e capacidade do servidor; armazenamento em MiB.
  version    = "16"
  sku_name   = "B_Standard_B1ms"
  storage_mb = 32768

  # Conta de administração usada apenas no bootstrap. O utilizador da aplicação é distinto.
  administrator_login    = "smarttasksadmin"
  administrator_password = var.pg_admin_password

  # Retenção curta para laboratório; sem backup georredundante.
  backup_retention_days        = 7
  geo_redundant_backup_enabled = false
  auto_grow_enabled            = false

  # Rede pública com autenticação e regras de firewall; não utilizar dados reais.
  public_network_access_enabled = true

  # Não forçar alteração da zona atribuída pelo Azure.
  lifecycle {
    ignore_changes = [zone]
  }

  tags = azurerm_resource_group.smarttasks.tags
}

# Base lógica smarttasks no servidor gerido.
resource "azurerm_postgresql_flexible_server_database" "smarttasks" {
  name      = "smarttasks"
  server_id = azurerm_postgresql_flexible_server.smarttasks.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# Autoriza apenas o IP público atual do PC, incluindo acesso local do k3d.
resource "azurerm_postgresql_flexible_server_firewall_rule" "local" {
  name             = "AllowLocalPC"
  server_id        = azurerm_postgresql_flexible_server.smarttasks.id
  start_ip_address = var.pg_client_ip
  end_ip_address   = var.pg_client_ip
}

# FQDN devolvido aos scripts para configurar todos os contentores.
output "postgres_host" {
  value = azurerm_postgresql_flexible_server.smarttasks.fqdn
}

output "postgres_database" {
  value = azurerm_postgresql_flexible_server_database.smarttasks.name
}

output "postgres_admin_user" {
  value = azurerm_postgresql_flexible_server.smarttasks.administrator_login
}
