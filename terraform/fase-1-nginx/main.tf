###############################################################
# FASE 1 – Nginx en EC2 Pública
# Crea: VPC, subredes, IGW, NAT GW, Security Groups, EC2+Nginx
###############################################################

terraform {
  required_version = ">= 1.3.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ─────────────────────────────────────────────
# LOCALS – etiquetes comunes
# ─────────────────────────────────────────────
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Phase       = "fase-1-nginx"
  }
}

# ─────────────────────────────────────────────
# VPC
# ─────────────────────────────────────────────
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.common_tags, {
    Name = var.vpc_name
  })
}

# ─────────────────────────────────────────────
# SUBREDES PÚBLIQUES (2 AZs)
# ─────────────────────────────────────────────
resource "aws_subnet" "public" {
  count             = length(var.public_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  # Les instàncies en subredes públiques reben IP pública automàticament
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-subnet-${count.index + 1}"
    Tier = "public"
  })
}

# ─────────────────────────────────────────────
# SUBREDES PRIVADES (2 AZs)
# ─────────────────────────────────────────────
resource "aws_subnet" "private" {
  count             = length(var.private_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  map_public_ip_on_launch = false

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-private-subnet-${count.index + 1}"
    Tier = "private"
  })
}

# ─────────────────────────────────────────────
# INTERNET GATEWAY
# ─────────────────────────────────────────────
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-igw"
  })
}

# ─────────────────────────────────────────────
# ELASTIC IP per al NAT Gateway
# ─────────────────────────────────────────────
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nat-eip"
  })

  depends_on = [aws_internet_gateway.main]
}

# ─────────────────────────────────────────────
# NAT GATEWAY (1 regional, en primera subred pública)
# En producció considera un NAT per AZ per HA total.
# ─────────────────────────────────────────────
resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nat-gw"
  })

  depends_on = [aws_internet_gateway.main]
}

# ─────────────────────────────────────────────
# TAULA DE RUTES PÚBLICA
# ─────────────────────────────────────────────
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-public-rt"
  })
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# ─────────────────────────────────────────────
# TAULA DE RUTES PRIVADA
# ─────────────────────────────────────────────
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-private-rt"
  })
}

resource "aws_route_table_association" "private" {
  count          = length(aws_subnet.private)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ─────────────────────────────────────────────
# SECURITY GROUP: ALB (Application Load Balancer)
# ─────────────────────────────────────────────
resource "aws_security_group" "alb_sg" {
  name        = "alb-sg"
  description = "ALB - HTTP HTTPS from Internet"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP from Internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from Internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "alb-sg"
  })
}

# ─────────────────────────────────────────────
# SECURITY GROUP: EC2 (instàncies WordPress/Nginx)
# ─────────────────────────────────────────────
resource "aws_security_group" "ec2_sg" {
  name        = "ec2-sg"
  description = "EC2 WordPress - HTTP from ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "HTTP from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  ingress {
    description = "HTTP direct access - Phase 1 without ALB"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH for administration - restrict to your IP in production"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "ec2-sg"
  })
}

# ─────────────────────────────────────────────
# SECURITY GROUP: RDS (base de dades Aurora)
# ─────────────────────────────────────────────
resource "aws_security_group" "rds_sg" {
  name        = "rds-sg"
  description = "RDS Aurora - MySQL from EC2 only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "MySQL from EC2 instances"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2_sg.id]
  }

  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "rds-sg"
  })
}

# ─────────────────────────────────────────────
# SECURITY GROUP: EFS (sistema de fitxers compartit)
# ─────────────────────────────────────────────
resource "aws_security_group" "efs_sg" {
  name        = "efs-sg"
  description = "EFS - NFS from EC2 only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "NFS from EC2 instances"
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2_sg.id]
  }

  egress {
    description = "All outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "efs-sg"
  })
}

# ─────────────────────────────────────────────
# EC2: Nginx en subred pública (Fase 1)
# ─────────────────────────────────────────────
resource "aws_instance" "nginx" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public[0].id
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  associate_public_ip_address = true

  # Key pair opcional – si es deixa buit no s'assigna
  key_name = var.key_name != "" ? var.key_name : null

  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -e

    # Actualitzar el sistema
    dnf update -y

    # Instal·lar Nginx
    dnf install -y nginx

    # Crear pàgina de prova personalitzada
    cat > /usr/share/nginx/html/index.html <<'HTML'
    <!DOCTYPE html>
    <html lang="ca">
    <head>
      <meta charset="UTF-8">
      <title>WordPress HA – Fase 1 OK</title>
      <style>
        body { font-family: Arial, sans-serif; text-align: center; margin-top: 100px; }
        h1   { color: #2c7be5; }
        .ok  { color: #28a745; font-size: 1.5em; }
      </style>
    </head>
    <body>
      <h1>WordPress HA – Terraform</h1>
      <p class="ok">&#10003; Fase 1: Nginx funcionant correctament!</p>
      <p>Instància EC2 amb Amazon Linux 2023</p>
    </body>
    </html>
    HTML

    # Habilitar i iniciar Nginx
    systemctl enable nginx
    systemctl start nginx
  EOF
  )

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nginx-ec2"
  })

  depends_on = [aws_internet_gateway.main]
}
