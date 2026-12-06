# ---------------------------------------------------------------------
# ALB Front — público
# ---------------------------------------------------------------------
resource "aws_security_group" "front_alb" {
  name        = "front-alb-sg"
  description = "ALB publico do frontend"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP da internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS da internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "front-alb-sg" }
}

# ---------------------------------------------------------------------
# EC2 Front — recebe somente do ALB público
# ---------------------------------------------------------------------
resource "aws_security_group" "front" {
  name        = "front-sg"
  description = "Frontend privado"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTP vindo do ALB Front"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.front_alb.id]
  }

  ingress {
    description = "SSH para administracao"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Docker Swarm control plane"
    from_port   = 2377
    to_port     = 2377
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication TCP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication UDP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm overlay VXLAN"
    from_port   = 4789
    to_port     = 4789
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "front-sg" }
}

# ---------------------------------------------------------------------
# EC2 Back — tráfego da aplicação pela rede overlay do Swarm (VXLAN 4789/UDP)
# ---------------------------------------------------------------------
resource "aws_security_group" "back" {
  name        = "back-sg"
  description = "Backend privado"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH para administracao"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "RabbitMQ AMQP (Spring) - somente dentro da VPC"
    from_port   = 5672
    to_port     = 5672
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "RabbitMQ painel de administracao - somente dentro da VPC"
    from_port   = 15672
    to_port     = 15672
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm control plane"
    from_port   = 2377
    to_port     = 2377
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication TCP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication UDP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm overlay VXLAN"
    from_port   = 4789
    to_port     = 4789
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "back-sg" }
}

# ---------------------------------------------------------------------
# EC2 OCR — tráfego da aplicação pela rede overlay do Swarm (VXLAN 4789/UDP)
# ---------------------------------------------------------------------
resource "aws_security_group" "ocr" {
  name        = "ocr-sg"
  description = "OCR privado"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH para administracao"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Docker Swarm control plane"
    from_port   = 2377
    to_port     = 2377
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication TCP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm node communication UDP"
    from_port   = 7946
    to_port     = 7946
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  ingress {
    description = "Docker Swarm overlay VXLAN"
    from_port   = 4789
    to_port     = 4789
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/20"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "ocr-sg" }
}

# ---------------------------------------------------------------------
# EC2 Grafana — dashboard analítica dedicada (lê MySQL + gold via Athena)
#   Acesso público direto na porta 3000 (restringível por CIDR).
# ---------------------------------------------------------------------
resource "aws_security_group" "grafana" {
  name        = "grafana-sg"
  description = "Dashboard Grafana (analitica) - acesso publico na 3000"
  vpc_id      = var.vpc_id

  ingress {
    description = "Grafana HTTP"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = var.grafana_ingress_cidrs
  }

  ingress {
    description = "SSH para administracao"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "grafana-sg" }
}

# ---------------------------------------------------------------------
# Banco — recebe MySQL somente do Backend
# ---------------------------------------------------------------------
resource "aws_security_group" "db" {
  name        = "db-sg"
  description = "Database privado"
  vpc_id      = var.vpc_id

  ingress {
    description     = "MySQL vindo do Backend"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.back.id]
  }

  ingress {
    description     = "MySQL vindo da dashboard Grafana"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.grafana.id]
  }

  ingress {
    description = "SSH para administracao"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "db-sg" }
}
