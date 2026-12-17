# Azure Container Apps: ambiente, identidade, permissões e execução da mesma imagem SmartTasks.

# Segredo da aplicação, fornecido por variável de ambiente e nunca fixado no código.
variable "pg_app_password" {
  type      = string
  sensitive = true
}

# Ambiente que disponibiliza a infraestrutura de execução gerida.
resource "azurerm_container_app_environment" "smarttasks" {
  name                = "cae-smarttasks-s13"
  location            = azurerm_resource_group.smarttasks.location
  resource_group_name = azurerm_resource_group.smarttasks.name

  # Perfil Consumption: capacidade de execução gerida pelo serviço.
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  tags = azurerm_resource_group.smarttasks.tags
}

# Identidade independente, reutilizada para obter a imagem.
resource "azurerm_user_assigned_identity" "smarttasks" {
  name                = "id-smarttasks-s13"
  location            = azurerm_resource_group.smarttasks.location
  resource_group_name = azurerm_resource_group.smarttasks.name
}

# Atribui AcrPull apenas no âmbito do registo ACR.
resource "azurerm_role_assignment" "acr_pull" {
  scope                = azurerm_container_registry.smarttasks.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.smarttasks.principal_id

  skip_service_principal_aad_check = true
}

# Aplicação SmartTasks — a instância Azure do laboratório.
resource "azurerm_container_app" "smarttasks" {
  name                         = "ca-smarttasks-s13"
  resource_group_name          = azurerm_resource_group.smarttasks.name
  container_app_environment_id = azurerm_container_app_environment.smarttasks.id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  # Associa a identidade gerida criada acima.
  identity {
    type = "UserAssigned"

    identity_ids = [
      azurerm_user_assigned_identity.smarttasks.id
    ]
  }

  # Indica o registo privado e a identidade que pode obter a imagem.
  registry {
    server   = azurerm_container_registry.smarttasks.login_server
    identity = azurerm_user_assigned_identity.smarttasks.id
  }

  # A password fica num segredo da Container App, referenciado no contentor.
  secret {
    name  = "pg-password"
    value = var.pg_app_password
  }

  # Entrada HTTPS na porta pública, encaminhada para a porta interna 8000.
  ingress {
    external_enabled           = true
    target_port                = 8000
    allow_insecure_connections = false

    # Esta revisão recebe 100% do tráfego da ACA.
    traffic_weight {
      percentage      = 100
      latest_revision = true
    }

    # Apenas o IPv4 público atual do PC pode aceder à aplicação.
    ip_security_restriction {
      name             = "AllowLocalPC"
      action           = "Allow"
      ip_address_range = "${var.pg_client_ip}/32"
    }
  }

  # Configuração das réplicas e do contentor.
  template {
    # Uma réplica ativa, para ter resposta durante a demonstração (pode gerar custos).
    min_replicas = 1
    max_replicas = 1

    container {
      name   = "smarttasks"
      # A mesma tag sessao13 publicada no ACR.
      image  = "${azurerm_container_registry.smarttasks.login_server}/smarttasks:sessao13"
      cpu    = 0.25
      memory = "0.5Gi"

      # Gera variáveis comuns de ligação à BD com TLS e validação de certificado.
      dynamic "env" {
        for_each = {
          APP_ENV           = "AZURE"
          PGHOST            = azurerm_postgresql_flexible_server.smarttasks.fqdn
          PGPORT            = "5432"
          PGDATABASE        = "smarttasks"
          PGUSER            = "smarttasksapp"
          PGSSLMODE         = "verify-full"
          PGSSLROOTCERT     = "/usr/local/lib/python3.12/site-packages/certifi/cacert.pem"
          PGCONNECT_TIMEOUT = "15"
        }

        content {
          name  = env.key
          value = env.value
        }
      }

      # Referencia o segredo em vez de escrever a password na definição ENV.
      env {
        name        = "PGPASSWORD"
        secret_name = "pg-password"
      }
    }
  }

  # Garante atribuição AcrPull e firewall antes do arranque da app.
  depends_on = [
    azurerm_role_assignment.acr_pull,
    azurerm_postgresql_flexible_server_firewall_rule.aca
  ]

  tags = azurerm_resource_group.smarttasks.tags
}

output "container_app_name" {
  value = azurerm_container_app.smarttasks.name
}

# URL obtido do domínio do ambiente; é usado na configuração HAProxy.
output "azure_url" {
  value = "https://${azurerm_container_app.smarttasks.name}.${azurerm_container_app_environment.smarttasks.default_domain}"
}
