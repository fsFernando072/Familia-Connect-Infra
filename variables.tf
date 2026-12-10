variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_name" {
  type    = string
  default = "vpc-familia-connect"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/20"
}

variable "public_subnet_a_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "public_subnet_b_cidr" {
  type    = string
  default = "10.0.2.0/24"
}

variable "front_subnet_a_cidr" {
  type    = string
  default = "10.0.3.0/24"
}

variable "front_subnet_b_cidr" {
  type    = string
  default = "10.0.4.0/24"
}

variable "back_subnet_a_cidr" {
  type    = string
  default = "10.0.5.0/24"
}

variable "back_subnet_b_cidr" {
  type    = string
  default = "10.0.6.0/24"
}

variable "db_subnet_a_cidr" {
  type    = string
  default = "10.0.7.0/24"
}

variable "ami_id" {
  type        = string
  default     = "ami-0c7217cdde317cfec"
  description = "Ubuntu Server 22.04 LTS (x86)"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "key_pair_name" {
  type    = string
  default = "myssh"
}

variable "back_instance_type" {
  type        = string
  default     = "t3.medium"
  description = "Tipo de instância das EC2 do Back (rodam o microserviço)."
}

variable "iam_instance_profile_name" {
  type        = string
  default     = "LabInstanceProfile"
  description = "Nome de um Instance Profile IAM já existente na conta."
}

variable "s3_bronze_bucket_name" {
  type    = string
  default = "familia-connect-bronze-g02"
}

variable "s3_silver_bucket_name" {
  type    = string
  default = "familia-connect-silver-g02"
}

variable "s3_gold_bucket_name" {
  type    = string
  default = "familia-connect-gold-g02"
}

variable "gold_municipio_foco" {
  type        = string
  default     = "355030"
  description = "Codigo IBGE (6 digitos, como vem do CadUnico/misocial) do municipio da curva de sazonalidade do gold. 355030 = Sao Paulo/SP"
}

variable "gold_meta_cestas" {
  type        = number
  default     = 100
  description = "Meta mensal de cestas basicas do CIFA; vira a linha de referencia no gold/kpi_sazonalidade"
}

variable "grafana_ingress_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs liberados a acessar a dashboard Grafana (porta 3000). Restrinja ao seu IP para mais seguranca."
}

variable "alert_emails" {
  type = list(string)
  default = [
    "anna.maegaki@sptech.school",
    "fernando.fsilva@sptech.school",
    "gabriel.castilho@sptech.school",
    "miguel.ramos@sptech.school",
    "joao.oliveiraneto@sptech.school",
  ]
  description = "Lista de e-mails que receberão os alarmes via SNS."
}

variable "ocr_space_api_key" {
  type        = string
  description = "API key do OCR.space para as instâncias OCR"
}

# ---------------------------------------------------------------------
# Banco de dados (consumidas pela instância db e pelo backend)
# ---------------------------------------------------------------------
variable "db_name" {
  type        = string
  default     = "familia_connect"
  description = "Nome do schema/banco usado no DB_URL do backend"
}

variable "db_username" {
  type        = string
  description = "Usuário MySQL criado na instância db e usado pelo backend para se conectar (DB_USERNAME)"
  sensitive   = true
}

variable "db_password" {
  type        = string
  description = "Senha MySQL criada na instância db e usada pelo backend para se conectar (DB_PASSWORD)"
  sensitive   = true
}

variable "db_type_ddl" {
  type        = string
  default     = "update"
  description = "Estratégia do Hibernate para o schema (create, create-drop, update, validate) — DB_TYPE_DDL do backend"
}

# ---------------------------------------------------------------------
# Backend
# ---------------------------------------------------------------------
variable "jwt_secret" {
  type        = string
  description = "Chave secreta (mínimo 32 caracteres) usada pelo backend para assinar os tokens JWT (JWT_SECRET)"
  sensitive   = true
}

variable "app_storage_type" {
  type        = string
  default     = "s3"
  description = "Estratégia de armazenamento de arquivos do backend: local ou s3 (APP_STORAGE_TYPE)"
}

variable "app_storage_s3_bucket" {
  type        = string
  default     = "familia-connect-gold-g02"
  description = "Local de armazenamento de arquivos do backend: local ou s3 (APP_STORAGE_S3_BUCKET)"
}

# ---------------------------------------------------------------------
# RabbitMQ (sobe no swarm junto com o back)
# ---------------------------------------------------------------------
variable "rabbitmq_username" {
  type        = string
  default     = "familiaconnect"
  description = "Usuário padrão do RabbitMQ (RABBITMQ_DEFAULT_USER) e do Spring (SPRING_RABBITMQ_USERNAME)"
  sensitive   = true
}

variable "rabbitmq_password" {
  type        = string
  description = "Senha padrão do RabbitMQ (RABBITMQ_DEFAULT_PASS) e do Spring (SPRING_RABBITMQ_PASSWORD)"
  sensitive   = true
}

variable "rabbitmq_exchange" {
  type        = string
  default     = "familia.carteirinhas"
  description = "Exchange do RabbitMQ que seria o broker de roteamento de mensagens"
}

variable "rabbitmq_binding" {
  type        = string
  default     = "binding.carteirinhas"
  description = "Binding do RabbitMQ que liga as filas para exchange"
}


variable "rabbitmq_queue" {
  type        = string
  default     = "queue.carteirinhas"
  description = "Fila do RabbitMQ que vai receber as mensagens"
}

variable "rabbitmq_queue_resposta" {
  type        = string
  default     = "queue.resposta"
  description = "Fila de resposta (processar-carteirinhas -> back)"
}

variable "rabbitmq_routing_resposta" {
  type        = string
  default     = "routing.resposta"
  description = "Routing key que liga a fila de resposta à exchange"
}

variable "processar_carteirinhas_image" {
  type        = string
  default     = "miguelramoslima/familia-connect:latest"
  description = "Imagem Docker Hub do serviço processar-carteirinhas, executado nas EC2 de back"
}

variable "mail_username" { 
  type = string
  description = "E-mail do remetente usado pelo backend para enviar e-mails (MAIL_USERNAME)" 
}

variable "mail_password" {
  type      = string
  sensitive = true
  description = "Senha do remetente usado pelo backend para enviar e-mails (MAIL_PASSWORD)"
}


# ---------------------------------------------------------------------
# SFTP restrito (roteiro-sftp-linux)
# ---------------------------------------------------------------------
# ---------------------------------------------------------------------
# Grafana
# ---------------------------------------------------------------------
variable "grafana_api_token" {
  type        = string
  description = "Segredo compartilhado entre o Grafana e o backend (GRAFANA_API_TOKEN nos dois). Use um valor longo e aleatório."
  sensitive   = true
}

variable "grafana_admin_password" {
  type        = string
  description = "Senha do usuário admin do Grafana (GF_SECURITY_ADMIN_PASSWORD)"
  sensitive   = true
}

variable "sftp_username" {
  type        = string
  default     = "familia_sftp"
  description = "Usuário Linux que acessa somente SFTP (sem shell), preso em /srv/familia-connect nos Fronts (managers do Swarm)"
}

variable "sftp_public_key" {
  type        = string
  description = "Conteúdo da chave PÚBLICA do cliente (ex: ~/.ssh/familiasftp.pub) autorizada no SFTP dos Fronts"
}
