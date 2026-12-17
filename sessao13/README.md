# SmartTasks — Sessão 13 | Cloud híbrida e multicloud

Ficheiros técnicos do laboratório. A aplicação está na raiz do repositório, e a infraestrutura e os scripts encontram-se em sessao13/. O projeto usa Docker, OpenTofu, Kubernetes local, Azure, AWS e HAProxy.

## 1. Obter o projeto no disco

No terminal Linux, numa diretoria de trabalho:

    git clone https://github.com/smartlearningci/smarttasks.git smarttasks-sessao13
    cd smarttasks-sessao13

Se o Git não estiver instalado, selecionar Code → Download ZIP no GitHub (branch main), extrair o projeto completo e abrir a pasta extraída. Docker e Docker Compose são necessários, com rede host disponível. A instalação original, se existente, deve estar desmontada antes de criar outra com os mesmos nomes.

## 2. Construir a imagem e iniciar o ambiente

    docker build --platform linux/amd64 -t smarttasks:sessao13 -f sessao13/Dockerfile.smarttasks .
    cd sessao13
    docker compose up -d --build
    docker compose exec cloud-admin bash

Dentro de cloud-admin, autenticar uma vez nas contas de laboratório:

    az login --use-device-code
    aws login --remote --region eu-north-1

Após confirmar as contas e os custos potenciais, levantar a infraestrutura:

    LAB_APPLY=YES bash scripts/00-levantar.sh

Abrir **http://localhost:8089** no browser do PC. Dentro do cloud-admin, o HAProxy original responde em http://127.0.0.1:8088. O Docker Desktop utiliza um segundo proxy na rede k3d, com a porta 8089 publicada apenas no loopback do PC. O comando utiliza os ficheiros OpenTofu, Kubernetes e HAProxy deste projeto. A receita de imagem atual usa os fontes existentes no GitHub e um adaptador de arranque; não é uma reprodução binária da imagem do ensaio anterior. A instalação automatizada precisa de um ensaio integral.

## 3. Testar

Dentro de cloud-admin:

    bash scripts/10-rodar-pedidos.sh 9

O comando envia nove pedidos e identifica o backend que respondeu. No terminal do PC (na pasta sessao13), testar o proxy publicado com `PROXY_URL=http://127.0.0.1:8089 bash scripts/10-rodar-pedidos.sh 30`. Para testar todos os dados partilhados e o failover, com reposição de Kubernetes:

    bash scripts/07-testar.sh

## Recuperar após mudança de IP público

Se ambos os proxies devolverem 503 e o acesso direto à Azure devolver 403, confirmar o IP público dentro de cloud-admin: 

    curl -4fsS https://api.ipify.org
    az containerapp ingress access-restriction list -g rg-smarttasks-s13 -n ca-smarttasks-s13 -o table

A mudança de IPv4 público pode bloquear simultaneamente a ACA, o PostgreSQL (incluindo Kubernetes) e o Security Group AWS. Não abrir as regras a toda a Internet. Para instalações deste pacote, executar dentro de cloud-admin:

    LAB_APPLY=YES bash scripts/08-atualizar-rede.sh

O script descobre o IP do PC e o IP atual da task Fargate, atualiza as regras com OpenTofu, aborta planos com mudanças inesperadas e regenera ambos os proxies. Se um plano for recusado, rever antes de aplicar. O IP da task é dinâmico; não fixar endereços do ensaio no código.

## Endereços para demonstração

- Kubernetes: http://localhost:8081.
- Azure: Portal Azure → Resource groups → rg-smarttasks-s13 → ca-smarttasks-s13 → Overview → Application URL; ou no cloud-admin: `az containerapp show -g rg-smarttasks-s13 -n ca-smarttasks-s13 --query properties.configuration.ingress.fqdn -o tsv` (prefixar https://).
- AWS: região eu-north-1 → ECS → smarttasks-s13 → Services → smarttasks → Tasks → task RUNNING → Networking → IP público/ENI → Public IPv4; usar http://IP:8000. A função discover_aws_ip em scripts/common.sh consulta ECS e a ENI. Não é um IP fixo.
- HAProxy: http://localhost:8089 no PC; http://127.0.0.1:8088 dentro de cloud-admin.

## Princípios e limites

- Docker local, k3d/Kubernetes, Traefik, Azure e AWS funcionam como três destinos independentes. Kubernetes local não gere ACA nem ECS.
- Azure ACR, PostgreSQL Flexible Server e Container Apps; AWS ECR, ECS Fargate, SSM, IAM, CloudWatch, VPC preexistente. Nenhuma VM criada pelo laboratório.
- Azure PostgreSQL é a base comum. A base local anterior permanece separada: o "migrar" muda o destino da ligação, **não copia dados** da BD local.
- A regra AllowAzureServices (0.0.0.0–0.0.0.0) é uma simplificação para o laboratório; inclui serviços de outras subscrições Azure. Não é uma configuração de produção. PostgreSQL em TLS com verificação da identidade. AWS e Kubernetes usam firewall com IP específico, e o acesso HTTP à aplicação AWS só é permitido ao IP público do PC. Não usar dados reais (aplicação não tem autenticação própria). Para produção usar rede privada, identidade e proteção de ingress adequadas.
- O HAProxy no PC é o ponto único de entrada; em caso de falha do PC, proxy ou base de dados comum não há alta disponibilidade integral. Não há DNS/IPS fixos na AWS; a mudança de IP requer atualização de rede. As verificações do HAProxy testam `/api/tasks`, não só `/health`.
- Recursos cloud podem gerar encargos. Confirmar planos/limites e permissões antes de criar; destruir no fim. A fase Azure/PG, ACA com uma réplica e Fargate podem faturar enquanto estão ativos. Não alterar o plano FREE da AWS sem decidir conscientemente.
- `tofu plan -target=...` só é usado no bootstrap para separar criação dos registos, publicação da imagem e arranque dos contentores. O restante plano é completo. Os ficheiros state e plan contêm segredos; nunca os publicar.
- Os providers estão fixados nas versões do ensaio (AzureRM 4.81.0, AWS 6.75.0). O Dockerfile original instala as versões disponíveis das ferramentas CLI; estas podem mudar. Verificar as versões antes da aula.

## Execução por ordem

| Ficheiro | Função |
|---|---|
| `scripts/01-preparar.sh` | Validar contas, imagem e versões, gerar segredos locais, registar providers e inicializar OpenTofu. |
| `scripts/02-local.sh` | Criar cluster k3d, importar imagens amd64, instalar PostgreSQL local com PVC, SmartTasks, Ingress. |
| `LAB_APPLY=YES bash scripts/03-azure.sh` | Criar ACR/BD/identidade, publicar imagem, criar utilizador aplicacional, criar ACA e testar. |
| `scripts/04-migrar-kubernetes.sh` | Ligar Kubernetes à BD comum Azure; testar TLS. |
| `LAB_APPLY=YES bash scripts/05-aws.sh` | Criar ECR/ECS e Fargate, publicar imagem, descobrir IP, criar firewall Azure. |
| `scripts/06-haproxy.sh` | Gerar configuração HAProxy real, copiar certificados e iniciar proxy. |
| `scripts/07-testar.sh` | Criar tarefa, confirmar nos três destinos, distribuir pedidos e simular falha; repor Kubernetes. |
| `LAB_APPLY=YES bash scripts/08-atualizar-rede.sh` | Atualizar o IP do PC e da task Fargate e recriar ambos os HAProxy se a rede mudou. |
| `LAB_DESTROY=YES bash scripts/09-destruir.sh --destroy` | Destruir AWS primeiro, Azure depois, cluster próprio e dois proxies próprios; eliminar dados. |

Executar como `bash scripts/<ficheiro>` dentro de cloud-admin. `LAB_APPLY=YES` e `LAB_DESTROY=YES` são confirmações explícitas para executar as operações. Os scripts guardam e aplicam o plano acabado de gerar; para revisão manual, consultar `tofu plan` antes de autorizar. Após um erro, examinar o estado e os logs antes de repetir. Não reaplicar planos antigos.

## Desmontar e repetir

**A destruição apaga os dados da BD remota e local.** O script utiliza apenas os states desta instalação, confirma a conta Azure/AWS e inclui apenas o cluster e proxies marcados pelo pacote. Não usar para o ensaio original. Após destruir, verificar `state list`, `az group exists --name rg-smarttasks-s13` (false) e a ausência do cluster ECS. Preservam-se a imagem SmartTasks, os providers, os logins e os segredos locais (fora do Git). Repetir fases 02–07 após voltar a confirmar autenticação e IP; executar fase 01 novamente se necessário. Para parar o contentor administrativo sem apagar state: `docker compose down` no PC. Isso não apaga serviços cloud: executar a destruição primeiro.

## Referências técnicas

- [OpenTofu — plan](https://opentofu.org/docs/cli/commands/plan/)
- [Azure — regras de firewall PostgreSQL](https://learn.microsoft.com/en-us/azure/postgresql/security/security-firewall-rules)
- [AWS — rede de tasks Fargate](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/fargate-task-networking.html)

## Estado do pacote

Ficheiros TF, YAML e HAProxy derivados do ensaio bem-sucedido. Os scripts e a parametrização precisam de um ensaio integral no PC antes de apresentar. Esta pasta não contém IDs de contas, IPs públicos pessoais, passwords, tokens ou state real. A imagem é construída a partir do código SmartTasks na raiz do repositório.
