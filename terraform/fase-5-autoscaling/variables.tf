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

# ─── Xarxa (de Fase 1) ───────────────────────
variable "vpc_id" {
  description = "ID de la VPC (Fase 1)"
  type        = string
}

variable "private_subnet_ids" {
  description = "IDs de les subredes privades per a l'ASG"
  type        = list(string)
}

variable "ec2_sg_id" {
  description = "ID del Security Group de les EC2 (Fase 1)"
  type        = string
}

# ─── ALB / TG (de Fase 2) ────────────────────
variable "target_group_arn" {
  description = "ARN del Target Group creat a Fase 2"
  type        = string
}

variable "alb_dns_name" {
  description = "DNS de l'ALB creat a Fase 2"
  type        = string
}

# ─── RDS (de Fase 2) ─────────────────────────
variable "rds_cluster_id" {
  description = "ID del cluster RDS Aurora (Fase 2)"
  type        = string
}

variable "db_host" {
  description = "Endpoint del cluster Aurora (Fase 2)"
  type        = string
}

variable "db_name" {
  description = "Nom de la base de dades WordPress"
  type        = string
  default     = "wordpressdb01"
}

variable "db_master_user" {
  description = "Usuari master RDS"
  type        = string
  default     = "admin"
}

variable "db_secret_arn" {
  description = "ARN del secret de Secrets Manager amb la contrasenya RDS"
  type        = string
  sensitive   = true
}

# ─── Launch Template / ASG ───────────────────
variable "ami_id" {
  description = "AMI d'Amazon Linux 2023"
  type        = string
  default     = "ami-0c02fb55731490381"
}

variable "instance_type" {
  description = "Tipus d'instància per a l'ASG"
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Key Pair SSH (opcional)"
  type        = string
  default     = ""
}

variable "desired_capacity" {
  description = "Nombre desitjat d'instàncies a l'ASG"
  type        = number
  default     = 2
}

variable "min_size" {
  description = "Nombre mínim d'instàncies a l'ASG"
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Nombre màxim d'instàncies a l'ASG"
  type        = number
  default     = 4
}

variable "health_check_grace_period" {
  description = "Temps (s) que l'ASG espera abans de comprovar la salut"
  type        = number
  default     = 300
}

# ─── Scaling Policies ────────────────────────
variable "cpu_target_high" {
  description = "% CPU per sobre del qual s'escala cap amunt"
  type        = number
  default     = 70
}

variable "cpu_target_low" {
  description = "% CPU per sota del qual s'escala cap avall"
  type        = number
  default     = 30
}

variable "scale_out_cooldown" {
  description = "Cooldown (s) entre scale-out consecutius"
  type        = number
  default     = 300
}

variable "scale_in_cooldown" {
  description = "Cooldown (s) entre scale-in consecutius"
  type        = number
  default     = 300
}
