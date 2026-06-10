# ─── EC2 Nginx ───────────────────────────────
output "nginx_public_ip" {
  description = "IP pública de la instància Nginx"
  value       = aws_instance.nginx.public_ip
}

output "nginx_public_dns" {
  description = "DNS pública de la instància Nginx"
  value       = aws_instance.nginx.public_dns
}

output "nginx_instance_id" {
  description = "ID de la instància EC2 Nginx"
  value       = aws_instance.nginx.id
}

output "nginx_url" {
  description = "URL per verificar Nginx"
  value       = "http://${aws_instance.nginx.public_ip}"
}

# ─── VPC ─────────────────────────────────────
output "vpc_id" {
  description = "ID de la VPC creada"
  value       = aws_vpc.main.id
}

output "vpc_cidr" {
  description = "CIDR block de la VPC"
  value       = aws_vpc.main.cidr_block
}

output "public_subnet_ids" {
  description = "IDs de les subredes públiques"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs de les subredes privades"
  value       = aws_subnet.private[*].id
}

# ─── Security Groups ─────────────────────────
output "alb_sg_id" {
  description = "ID del Security Group de l'ALB"
  value       = aws_security_group.alb_sg.id
}

output "ec2_sg_id" {
  description = "ID del Security Group de les instàncies EC2"
  value       = aws_security_group.ec2_sg.id
}

output "rds_sg_id" {
  description = "ID del Security Group de RDS"
  value       = aws_security_group.rds_sg.id
}

output "efs_sg_id" {
  description = "ID del Security Group d'EFS"
  value       = aws_security_group.efs_sg.id
}

# ─── NAT Gateway ─────────────────────────────
output "nat_gateway_id" {
  description = "ID del NAT Gateway"
  value       = aws_nat_gateway.main.id
}

output "nat_public_ip" {
  description = "IP elàstica del NAT Gateway"
  value       = aws_eip.nat.public_ip
}
