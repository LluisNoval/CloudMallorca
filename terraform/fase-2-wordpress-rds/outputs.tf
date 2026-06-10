# ─── RDS Aurora ──────────────────────────────
output "rds_cluster_endpoint" {
  description = "Endpoint del cluster Aurora (writer)"
  value       = aws_rds_cluster.wordpress.endpoint
}

output "rds_reader_endpoint" {
  description = "Endpoint del reader del cluster Aurora"
  value       = aws_rds_cluster.wordpress.reader_endpoint
}

output "rds_cluster_id" {
  description = "ID del cluster RDS Aurora"
  value       = aws_rds_cluster.wordpress.id
}

output "rds_cluster_port" {
  description = "Port de connexió Aurora MySQL"
  value       = aws_rds_cluster.wordpress.port
}

output "db_name" {
  description = "Nom de la base de dades WordPress"
  value       = aws_rds_cluster.wordpress.database_name
}

output "db_secret_arn" {
  description = "ARN del secret de Secrets Manager amb les credencials RDS"
  value       = aws_secretsmanager_secret.db_password.arn
  sensitive   = true
}

# ─── EC2 WordPress ───────────────────────────
output "wordpress_private_ip" {
  description = "IP privada de la instància WordPress"
  value       = aws_instance.wordpress.private_ip
}

output "wordpress_instance_id" {
  description = "ID de la instància EC2 WordPress"
  value       = aws_instance.wordpress.id
}

# ─── ALB ─────────────────────────────────────
output "alb_dns_name" {
  description = "DNS del Application Load Balancer"
  value       = aws_lb.wordpress.dns_name
}

output "alb_arn" {
  description = "ARN del Application Load Balancer"
  value       = aws_lb.wordpress.arn
}

output "alb_url" {
  description = "URL completa per accedir a WordPress"
  value       = "http://${aws_lb.wordpress.dns_name}"
}

# ─── Target Group ────────────────────────────
output "target_group_arn" {
  description = "ARN del Target Group (necessari per a Fase 5)"
  value       = aws_lb_target_group.wordpress.arn
}

output "target_group_name" {
  description = "Nom del Target Group"
  value       = aws_lb_target_group.wordpress.name
}
