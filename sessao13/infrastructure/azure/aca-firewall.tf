# Firewall da BD para ACA. Simplificação de laboratório: 0.0.0.0 inclui serviços de quaisquer subscrições Azure.

resource "azurerm_postgresql_flexible_server_firewall_rule" "aca" {
  name             = "AllowAzureServices"
  server_id        = azurerm_postgresql_flexible_server.smarttasks.id
  # A combinação 0.0.0.0/0.0.0.0 representa AllowAzureServices, não uma regra exclusiva da nossa ACA.
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}
