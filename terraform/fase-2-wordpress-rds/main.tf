###############################################################
# FASE 2 – WordPress + RDS Aurora MySQL
# Crea: RDS Aurora, EC2 WordPress, ALB, Target Group
# Prerequisit: Fase 1 desplegada (VPC, subredes, SGs)
###############################################################

terraform {
  required_version = ">= 1.3.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# ─────────────────────────────────────────────
# LOCALS
# ─────────────────────────────────────────────
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Phase       = "fase-2-wordpress-rds"
  }
}

# ─────────────────────────────────────────────
# CONTRASENYA ALEATÒRIA (no s'hardcodeja mai)
# ─────────────────────────────────────────────
resource "random_password" "db_master_password" {
  length           = 20
  special          = true
  # Aurora MySQL no accepta @, ", /, ' ni espais
  override_special = "!#$%^&*()-_=+"
}

# ─────────────────────────────────────────────
# SECRET MANAGER: guardar la contrasenya de forma segura
# ─────────────────────────────────────────────
resource "aws_secretsmanager_secret" "db_password" {
  name                    = "${var.project_name}/rds/master-password"
  description             = "Contrasenya master de RDS Aurora WordPress"
  recovery_window_in_days = 0 # Elimina immediatament (útil al Learner Lab)

  tags = local.common_tags
}

resource "aws_secretsmanager_secret_version" "db_password" {
  secret_id = aws_secretsmanager_secret.db_password.id
  secret_string = jsonencode({
    username = var.db_master_user
    password = random_password.db_master_password.result
    dbname   = var.db_name
  })
}

# ─────────────────────────────────────────────
# DB SUBNET GROUP (subredes privades)
# ─────────────────────────────────────────────
resource "aws_db_subnet_group" "wordpress" {
  name        = "${var.project_name}-db-subnet-group"
  description = "Subnet group per a Aurora MySQL WordPress (subredes privades)"
  subnet_ids  = var.private_subnet_ids

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-db-subnet-group"
  })
}

# ─────────────────────────────────────────────
# RDS AURORA MYSQL – CLUSTER
# ─────────────────────────────────────────────
resource "aws_rds_cluster" "wordpress" {
  cluster_identifier      = "wordpress-db"
  engine                  = "aurora-mysql"
  engine_version          = var.db_engine_version
  database_name           = var.db_name
  master_username         = var.db_master_user
  master_password         = random_password.db_master_password.result

  db_subnet_group_name    = aws_db_subnet_group.wordpress.name
  vpc_security_group_ids  = [var.rds_sg_id]

  # Fase 2: sense Multi-AZ (s'activa a Fase 5)
  availability_zones      = []

  # Backup i manteniment
  backup_retention_period = 1
  preferred_backup_window = "03:00-04:00"

  # Esborrat sense snapshot final (útil per a labs)
  skip_final_snapshot     = true
  deletion_protection     = false

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-aurora-cluster"
  })

  depends_on = [aws_db_subnet_group.wordpress]
}

# ─────────────────────────────────────────────
# RDS AURORA MYSQL – INSTÀNCIA (writer)
# ─────────────────────────────────────────────
resource "aws_rds_cluster_instance" "writer" {
  identifier         = "${var.project_name}-aurora-writer"
  cluster_identifier = aws_rds_cluster.wordpress.id
  instance_class     = var.db_instance_class
  engine             = aws_rds_cluster.wordpress.engine
  engine_version     = aws_rds_cluster.wordpress.engine_version

  # Subred privada (primer AZ)
  db_subnet_group_name = aws_db_subnet_group.wordpress.name

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-aurora-writer"
    Role = "writer"
  })
}

# ─────────────────────────────────────────────
# APPLICATION LOAD BALANCER
# ─────────────────────────────────────────────
resource "aws_lb" "wordpress" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.alb_sg_id]
  subnets            = var.public_subnet_ids

  # Protecció contra eliminació accidental
  enable_deletion_protection = false

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-alb"
  })
}

# ─────────────────────────────────────────────
# TARGET GROUP per a WordPress
# ─────────────────────────────────────────────
resource "aws_lb_target_group" "wordpress" {
  name     = "${var.project_name}-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 10
    interval            = 30
    matcher             = "200,301,302" # WordPress fa redirects
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-tg"
  })
}

# ─────────────────────────────────────────────
# ALB LISTENER (HTTP:80)
# ─────────────────────────────────────────────
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.wordpress.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.wordpress.arn
  }
}

# ─────────────────────────────────────────────
# EC2: WordPress en subred privada
# ─────────────────────────────────────────────
resource "aws_instance" "wordpress" {
  ami                         = var.ami_id
  instance_type               = var.wordpress_instance_type
  subnet_id                   = var.private_subnet_ids[0]
  vpc_security_group_ids      = [var.ec2_sg_id]
  associate_public_ip_address = false

  key_name = var.key_name != "" ? var.key_name : null

  user_data = base64encode(templatefile("${path.module}/userdata-wordpress.sh.tpl", {
    db_host     = aws_rds_cluster.wordpress.endpoint
    db_name     = var.db_name
    db_user     = var.db_master_user
    db_password = random_password.db_master_password.result
    alb_dns     = aws_lb.wordpress.dns_name
  }))

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-wordpress-ec2"
  })

  depends_on = [
    aws_rds_cluster_instance.writer,
    aws_lb.wordpress,
  ]
}

# ─────────────────────────────────────────────
# REGISTRAR EC2 AL TARGET GROUP
# ─────────────────────────────────────────────
resource "aws_lb_target_group_attachment" "wordpress" {
  target_group_arn = aws_lb_target_group.wordpress.arn
  target_id        = aws_instance.wordpress.id
  port             = 80
}
