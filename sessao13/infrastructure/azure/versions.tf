# Versões do OpenTofu e do provider AzureRM; state isolado neste laboratório.

terraform {
  # Versão mínima do OpenTofu.
  required_version = ">= 1.10.0"

  # O provider traduz os recursos HCL em operações da API Azure.
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.81.0"
    }
  }

  # O state mapeia recursos reais para as definições HCL; nunca publicar no Git.
  backend "local" {
    path = "../../state/azure.tfstate"
  }
}
