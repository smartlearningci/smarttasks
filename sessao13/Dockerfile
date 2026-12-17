# Imagem cloud-admin: ferramentas de infraestrutura em Docker, não a aplicação SmartTasks.

# Base Linux Ubuntu; ferramentas para amd64.
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Instala utilitários, Docker CLI e Python usado pelos scripts auxiliares.
RUN apt-get update && apt-get install -y \
    curl wget unzip git jq \
    ca-certificates gnupg \
    openssh-client iputils-ping \
    dnsutils netcat-openbsd \
    python3 python3-pip \
    docker.io \
    && rm -rf /var/lib/apt/lists/*

# OpenTofu
RUN curl -fsSL \
    https://get.opentofu.org/install-opentofu.sh \
    -o /tmp/install-opentofu.sh \
    && bash /tmp/install-opentofu.sh \
    --install-method deb \
    && rm /tmp/install-opentofu.sh

# Azure CLI
RUN curl -sL https://aka.ms/InstallAzureCLIDeb \
    | bash

# AWS CLI
RUN curl -fsSL \
    https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip \
    -o /tmp/awscliv2.zip \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscliv2.zip

# kubectl
RUN curl -fsSL \
    "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" \
    -o /usr/local/bin/kubectl \
    && chmod +x /usr/local/bin/kubectl

# k3d
RUN curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh \
    | bash

# O Compose monta aqui os ficheiros do laboratório.
WORKDIR /workspace

# Mantém o contentor em execução para receber docker compose exec.
CMD ["sleep", "infinity"]
