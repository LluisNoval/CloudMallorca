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

variable "vpc_name" {
  description = "Nom (Name tag) de la VPC"
  type        = string
  default     = "vpc-lab-ha"
}

variable "vpc_cidr" {
  description = "CIDR block de la VPC principal"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDRs de les subredes públiques (una per AZ)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDRs de les subredes privades (una per AZ)"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.20.0/24"]
}

variable "availability_zones" {
  description = "Zones de disponibilitat a usar"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "instance_type" {
  description = "Tipus d'instància EC2 per a Nginx"
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "AMI d'Amazon Linux 2023 (us-east-1)"
  type        = string
  default     = "ami-0c02fb55731490381"
}

variable "key_name" {
  description = "Nom del Key Pair per accés SSH (deixar buit si no cal)"
  type        = string
  default     = ""
}
