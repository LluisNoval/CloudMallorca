variable "aws_region" {
  description = "Regió AWS"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Entorn de desplegament"
  type        = string
  default     = "learner-lab"
}

variable "project_name" {
  description = "Nom del projecte"
  type        = string
  default     = "wordpress-ha"
}

# ─── Xarxa (valors de Fase 1) ────────────────
variable "vpc_id" {
  description = "ID de la VPC creada a Fase 1"
  type        = string
}

variable "public_subnet_ids" {
  description = "IDs de les subredes públiques (per a l'ALB)"
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "IDs de les subredes privades (per a EC2 i RDS)"
  type        = list(string)
}

variable "alb_sg_id" {
  description = "ID del Security Group de l'ALB (Fase 1)"
  type        = string
}

variable "ec2_sg_id" {
  description = "ID del Security Group de les EC2 (Fase 1)"
  type        = string
}

variable "rds_sg_id" {
  description = "ID del Security Group de RDS (Fase 1)"
  type        = string
}

# ─── RDS Aurora ──────────────────────────────
variable "db_name" {
  description = "Nom de la base de dades WordPress"
  type        = string
  default     = "wordpressdb01"
}

variable "db_master_user" {
  description = "Usuari master de la base de dades"
  type        = string
  default     = "admin"
}

variable "db_instance_class" {
  description = "Classe de la instància RDS Aurora"
  type        = string
  default     = "db.t3.medium"
}

variable "db_engine_version" {
  description = "Versió del motor Aurora MySQL"
  type        = string
  default     = "8.0.mysql_aurora.3.04.0"
}

# ─── EC2 WordPress ───────────────────────────
variable "wordpress_instance_type" {
  description = "Tipus d'instància EC2 per a WordPress"
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "AMI d'Amazon Linux 2023 (us-east-1)"
  type        = string
  default     = "ami-0c02fb55731490381"
}

variable "key_name" {
  description = "Nom del Key Pair per accés SSH (opcional)"
  type        = string
  default     = ""
}

# ─── ALB ─────────────────────────────────────
variable "health_check_path" {
  description = "Path del health check de l'ALB"
  type        = string
  default     = "/wp-login.php"
}
