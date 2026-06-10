# ─── Auto Scaling Group ──────────────────────
output "asg_name" {
  description = "Nom de l'Auto Scaling Group"
  value       = aws_autoscaling_group.wordpress.name
}

output "asg_arn" {
  description = "ARN de l'Auto Scaling Group"
  value       = aws_autoscaling_group.wordpress.arn
}

output "asg_desired_capacity" {
  description = "Capacitat desitjada de l'ASG"
  value       = aws_autoscaling_group.wordpress.desired_capacity
}

# ─── Launch Template ─────────────────────────
output "launch_template_id" {
  description = "ID del Launch Template"
  value       = aws_launch_template.wordpress.id
}

output "launch_template_version" {
  description = "Última versió del Launch Template"
  value       = aws_launch_template.wordpress.latest_version
}

# ─── Scaling Policies ────────────────────────
output "scale_out_policy_arn" {
  description = "ARN de la política de scale-out"
  value       = aws_autoscaling_policy.scale_out.arn
}

output "scale_in_policy_arn" {
  description = "ARN de la política de scale-in"
  value       = aws_autoscaling_policy.scale_in.arn
}

# ─── CloudWatch Alarms ───────────────────────
output "cpu_high_alarm_name" {
  description = "Nom de l'alarma CloudWatch per a CPU alta"
  value       = aws_cloudwatch_metric_alarm.cpu_high.alarm_name
}

output "cpu_low_alarm_name" {
  description = "Nom de l'alarma CloudWatch per a CPU baixa"
  value       = aws_cloudwatch_metric_alarm.cpu_low.alarm_name
}

# ─── RDS Replica ─────────────────────────────
output "rds_reader_instance_id" {
  description = "ID de la instància reader RDS Aurora (Multi-AZ)"
  value       = aws_rds_cluster_instance.reader.id
}

output "rds_reader_availability_zone" {
  description = "AZ on s'ha desplegat el reader node"
  value       = aws_rds_cluster_instance.reader.availability_zone
}

output "rds_multi_az_status" {
  description = "Resum de l'estat Multi-AZ d'Aurora"
  value       = "Writer: ${var.rds_cluster_id}-writer | Reader: ${aws_rds_cluster_instance.reader.id} (${aws_rds_cluster_instance.reader.availability_zone})"
}

# ─── IAM ─────────────────────────────────────
output "ec2_instance_profile_name" {
  description = "Nom de l'instance profile IAM per a les EC2 de l'ASG"
  value       = data.aws_iam_instance_profile.lab.name
}

# ─── ALB (compartit de Fase 2) ───────────────
output "alb_dns_name" {
  description = "DNS de l'ALB (de Fase 2, compartit)"
  value       = var.alb_dns_name
}

output "wordpress_url" {
  description = "URL de WordPress via ALB"
  value       = "http://${var.alb_dns_name}"
}
