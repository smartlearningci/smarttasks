# AWS ECS/Fargate: rede, permissões, segredo, logs, definição da task e serviço.

# FQDN do PostgreSQL Azure, obtido pelo output da fase Azure.
variable "pg_host" {
  type = string
}

# Password do utilizador aplicacional; o state deve permanecer protegido.
variable "pg_app_password" {
  type      = string
  sensitive = true
}

# IPv4 do PC autorizado a aceder à porta da aplicação AWS.
variable "pg_client_ip" {
  type = string
}

# Consulta a VPC default existente (não cria nem destrói a VPC).
data "aws_vpc" "default" {
  default = true
}

# Consulta as sub-redes default da VPC nas zonas disponíveis.
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# Firewall da task Fargate; limita acesso à aplicação ao PC.
resource "aws_security_group" "smarttasks" {
  name        = "smarttasks-s13"
  description = "SmartTasks laboratory"
  vpc_id      = data.aws_vpc.default.id

  # Apenas TCP 8000 e o IPv4 individual /32.
  ingress {
    from_port   = 8000
    to_port     = 8000
    protocol    = "tcp"
    cidr_blocks = ["${var.pg_client_ip}/32"]
  }

  # Saída necessária para registos, logs e a base de dados Azure.
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# SecureString entrega o segredo PostgreSQL à task; não guardar no código.
resource "aws_ssm_parameter" "postgres_password" {
  name  = "/smarttasks/s13/postgres-password"
  type  = "SecureString"
  value = var.pg_app_password
}

# Role que o serviço ECS assume para executar a task.
resource "aws_iam_role" "ecs_execution" {
  name = "smarttasks-s13-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })
}

# Política gerida para obter imagens do ECR e enviar logs.
resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Autoriza exclusivamente a leitura do parâmetro SSM desta aplicação.
resource "aws_iam_role_policy" "ssm_access" {
  name = "smarttasks-ssm"
  role = aws_iam_role.ecs_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameters"]
      Resource = aws_ssm_parameter.postgres_password.arn
    }]
  })
}

# Grupo de logs com retenção de um dia para o laboratório.
resource "aws_cloudwatch_log_group" "smarttasks" {
  name              = "/ecs/smarttasks-s13"
  retention_in_days = 1
}

# Receita de execução: Fargate, rede awsvpc, 0,25 vCPU e 512 MiB.
resource "aws_ecs_task_definition" "smarttasks" {
  family                   = "smarttasks-s13"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn

  # A tag foi construída para Linux x86_64.
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  # A definição do contentor é convertida em JSON para a API ECS.
  container_definitions = jsonencode([{
    name      = "smarttasks"
    image     = "${aws_ecr_repository.smarttasks.repository_url}:sessao13"
    essential = true

    # A aplicação escuta na porta 8000.
    portMappings = [{
      containerPort = 8000
      protocol      = "tcp"
    }]

    # Aguarda acesso à BD Azure e só depois inicia o servidor; evita arrancar antes da firewall.
    command = [
      "sh", "-c",
      "until python -c 'from app.db import connect; c=connect(); c.close()' >/dev/null 2>&1; do echo 'A aguardar PostgreSQL Azure'; sleep 10; done; exec python -m app.bootstrap"
    ]

    # Dados de ligação comuns; validação TLS via PGSSLMODE verify-full.
    environment = [
      for k, v in {
        APP_ENV           = "AWS"
        PGHOST            = var.pg_host
        PGPORT            = "5432"
        PGDATABASE        = "smarttasks"
        PGUSER            = "smarttasksapp"
        PGSSLMODE         = "verify-full"
        PGSSLROOTCERT     = "/usr/local/lib/python3.12/site-packages/certifi/cacert.pem"
        PGCONNECT_TIMEOUT = "15"
        } : {
        name  = k
        value = v
      }
    ]

    # Injeta a password a partir do SSM SecureString.
    secrets = [{
      name      = "PGPASSWORD"
      valueFrom = aws_ssm_parameter.postgres_password.arn
    }]

    # Envia logs do contentor para CloudWatch.
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.smarttasks.name
        awslogs-region        = "eu-north-1"
        awslogs-stream-prefix = "ecs"
      }
    }
  }])
}

# O serviço procura manter uma task Fargate em execução.
resource "aws_ecs_service" "smarttasks" {
  name            = "smarttasks"
  cluster         = aws_ecs_cluster.smarttasks.id
  task_definition = aws_ecs_task_definition.smarttasks.arn
  # Quantidade de tasks desejada: uma neste laboratório.
  desired_count   = 1
  launch_type     = "FARGATE"

  # A task usa sub-redes default, IP público dinâmico e Security Group definido acima.
  network_configuration {
    subnets          = data.aws_subnets.default.ids
    assign_public_ip = true
    security_groups  = [aws_security_group.smarttasks.id]
  }

  # Só arranca após as permissões de execução e de leitura do segredo.
  depends_on = [
    aws_iam_role_policy_attachment.ecs_execution,
    aws_iam_role_policy.ssm_access
  ]
}
