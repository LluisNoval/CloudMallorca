variable "aws_region" {
  description = "Regió AWS on desplegar la infraestructura"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Nom de l'entorn (learner-lab, dev, prod...)"
  type        = string
  default     = "learner-lab"
}

variable "project_name" {
  description = "Nom del projecte, usat per als tags i noms de recursos"
  type        = string
  default     = "wordpress-ha"
}
