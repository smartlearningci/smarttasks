# Configuração do provider Azure. A autenticação usa az login dentro de cloud-admin.

provider "azurerm" {
  features {}

  # O script de preparação regista os namespaces necessários de forma explícita.
  resource_provider_registrations = "none"
}
