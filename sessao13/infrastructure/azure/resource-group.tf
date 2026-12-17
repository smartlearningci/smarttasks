# Grupo de recursos que agrega a infraestrutura Azure da sessão 13.

resource "azurerm_resource_group" "smarttasks" {
  # Usa as variáveis definidas em variables.tf.
  name     = var.resource_group_name
  location = var.location

  # Etiquetas para reconhecer a propriedade e finalidade dos recursos.
  tags = {
    Project     = "SmartTasks"
    Session     = "13"
    Environment = "Lab"
    ManagedBy   = "OpenTofu"
  }
}
