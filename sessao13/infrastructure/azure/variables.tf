# Parâmetros de entrada da infraestrutura Azure. Os valores podem ser fornecidos pelo ambiente (TF_VAR_*).

# Região dos recursos; mudar numa instalação existente pode exigir substituição.
variable "location" {
  type    = string
  default = "spaincentral"
}

# Grupo exclusivo que agrega os recursos da sessão 13.
variable "resource_group_name" {
  type    = string
  default = "rg-smarttasks-s13"
}

# Nome globalmente único do ACR; o script gera um sufixo aleatório.
variable "acr_name" {
  type = string
}
