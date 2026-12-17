# Firewall da BD Azure para o endereço público dinâmico da task AWS Fargate.

# Começa sem valor; o IP só é conhecido depois de criar a task ECS.
variable "aws_task_ip" {
  type    = string
  default = null
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "aws" {
  # Cria zero regras antes de haver IP, ou uma regra específica depois.
  count            = var.aws_task_ip == null ? 0 : 1
  name             = "AllowAWSFargate"
  server_id        = azurerm_postgresql_flexible_server.smarttasks.id
  # Início e fim iguais: permite apenas um endereço IPv4.
  start_ip_address = var.aws_task_ip
  end_ip_address   = var.aws_task_ip
}
