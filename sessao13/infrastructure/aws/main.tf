# AWS: provider, state isolado, registo de imagens ECR e cluster ECS.

terraform {
  required_version = ">= 1.10.0"

  # Versão fixa do provider AWS para reproduzir o ensaio.
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
  }

  # State da AWS separado do state Azure. Não publicar.
  backend "local" {
    path = "../../state/aws.tfstate"
  }
}

# Perfil smarttasks-tofu com credenciais temporárias e região Estocolmo.
provider "aws" {
  region  = "eu-north-1"
  profile = "smarttasks-tofu"

  # Identifica os recursos criados por este laboratório.
  default_tags {
    tags = {
      Project     = "SmartTasks"
      Session     = "13"
      Environment = "Lab"
      ManagedBy   = "OpenTofu"
    }
  }
}

# Registo privado de imagens; o script publica a tag sessao13.
resource "aws_ecr_repository" "smarttasks" {
  name         = "smarttasks"
  # Permite eliminar o registo mesmo com imagens durante a desmontagem.
  force_delete = true
}

# Cluster lógico ECS; Fargate executa os contentores sem instâncias EC2 próprias.
resource "aws_ecs_cluster" "smarttasks" {
  name = "smarttasks-s13"
}

# URL do repositório, necessário para publicar a imagem.
output "ecr_url" {
  value = aws_ecr_repository.smarttasks.repository_url
}

output "ecs_cluster" {
  value = aws_ecs_cluster.smarttasks.name
}
