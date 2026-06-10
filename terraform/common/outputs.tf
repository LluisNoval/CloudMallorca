# Outputs globals compartits entre fases
# Cada fase té els seus propis outputs.tf

output "aws_region" {
  description = "Regió AWS configurada"
  value       = var.aws_region
}

output "environment" {
  description = "Entorn desplegat"
  value       = var.environment
}

output "project_name" {
  description = "Nom del projecte"
  value       = var.project_name
}
