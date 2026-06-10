###############################################################
# FASE 5 – Auto Scaling Group + Alta Disponibilitat
# Crea: Launch Template, ASG, Scaling Policies, RDS Replica
# Prerequisits: Fase 1 (VPC/SGs) + Fase 2 (ALB/TG/RDS)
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
# LOCALS
# ─────────────────────────────────────────────
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Phase       = "fase-5-autoscaling"
  }
}

# ─────────────────────────────────────────────
# RECUPERAR CONTRASENYA DES DE SECRETS MANAGER
# L'ASG necessita la contrasenya per al User Data
# ─────────────────────────────────────────────
data "aws_secretsmanager_secret_version" "db_password" {
  secret_id = var.db_secret_arn
}

locals {
  db_credentials = jsondecode(data.aws_secretsmanager_secret_version.db_password.secret_string)
}

# ─────────────────────────────────────────────
# IAM INSTANCE PROFILE
# El Learner Lab no permet crear IAM Roles.
# Usem LabInstanceProfile que ja existeix al lab.
# ─────────────────────────────────────────────
data "aws_iam_instance_profile" "lab" {
  name = "LabInstanceProfile"
}

# ─────────────────────────────────────────────
# LAUNCH TEMPLATE
# ─────────────────────────────────────────────
resource "aws_launch_template" "wordpress" {
  name_prefix   = "${var.project_name}-lt-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  key_name = var.key_name != "" ? var.key_name : null

  iam_instance_profile {
    arn = data.aws_iam_instance_profile.lab.arn
  }

  network_interfaces {
    associate_public_ip_address = false
    security_groups             = [var.ec2_sg_id]
  }

  # Monitoratge detallat (recomanat per a scaling reactiu)
  monitoring {
    enabled = true
  }

  user_data = base64encode(templatefile("${path.module}/userdata-asg-wordpress.sh.tpl", {
    db_host     = var.db_host
    db_name     = var.db_name
    db_user     = local.db_credentials.username
    db_password = local.db_credentials.password
    alb_dns     = var.alb_dns_name
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${var.project_name}-asg-instance"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${var.project_name}-asg-volume"
    })
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-launch-template"
  })

  # Cada canvi crea una nova versió del LT (no substitueix)
  lifecycle {
    create_before_destroy = true
  }
}

# ─────────────────────────────────────────────
# AUTO SCALING GROUP
# ─────────────────────────────────────────────
resource "aws_autoscaling_group" "wordpress" {
  name = "${var.project_name}-asg"

  # Subredes privades en 2 AZs per a HA
  vpc_zone_identifier = var.private_subnet_ids

  desired_capacity = var.desired_capacity
  min_size         = var.min_size
  max_size         = var.max_size

  target_group_arns = [var.target_group_arn]

  # Usa el health check de l'ALB (més fiable que EC2 per a webs)
  health_check_type         = "ELB"
  health_check_grace_period = var.health_check_grace_period

  launch_template {
    id      = aws_launch_template.wordpress.id
    version = "$Latest"
  }

  # Estratègia de terminació: elimina primer la instància més antiga
  termination_policies = ["OldestInstance"]

  # Instàncies noves han d'estar healthy abans de continuar un rolling update
  wait_for_capacity_timeout = "10m"

  # Propagar tags a les instàncies de l'ASG
  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "${var.project_name}-asg-instance"
    })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    create_before_destroy = true
    # Ignora canvis de desired_capacity fets manualment (p.ex. via consola)
    ignore_changes = [desired_capacity]
  }

  depends_on = [aws_launch_template.wordpress]
}

# ─────────────────────────────────────────────
# SCALING POLICY – Scale Out (CPU alta)
# ─────────────────────────────────────────────
resource "aws_autoscaling_policy" "scale_out" {
  name                   = "${var.project_name}-scale-out"
  autoscaling_group_name = aws_autoscaling_group.wordpress.name
  policy_type            = "SimpleScaling"
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
  cooldown               = var.scale_out_cooldown
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${var.project_name}-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 120
  statistic           = "Average"
  threshold           = var.cpu_target_high
  alarm_description   = "Escala cap amunt quan la CPU supera el ${var.cpu_target_high}%"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.wordpress.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_out.arn]

  tags = local.common_tags
}

# ─────────────────────────────────────────────
# SCALING POLICY – Scale In (CPU baixa)
# ─────────────────────────────────────────────
resource "aws_autoscaling_policy" "scale_in" {
  name                   = "${var.project_name}-scale-in"
  autoscaling_group_name = aws_autoscaling_group.wordpress.name
  policy_type            = "SimpleScaling"
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
  cooldown               = var.scale_in_cooldown
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "${var.project_name}-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 3
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 120
  statistic           = "Average"
  threshold           = var.cpu_target_low
  alarm_description   = "Escala cap avall quan la CPU baixa del ${var.cpu_target_low}%"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.wordpress.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_in.arn]

  tags = local.common_tags
}

# ─────────────────────────────────────────────
# RDS AURORA REPLICA (Multi-AZ per a HA)
# Afegeix un reader node al cluster existent de Fase 2
# ─────────────────────────────────────────────
resource "aws_rds_cluster_instance" "reader" {
  identifier         = "${var.project_name}-aurora-reader"
  cluster_identifier = var.rds_cluster_id
  instance_class     = "db.t3.medium"
  engine             = "aurora-mysql"

  # El lector s'assigna automàticament a una AZ diferent del writer
  promotion_tier = 1

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-aurora-reader"
    Role = "reader"
  })
}
