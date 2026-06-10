# Fase 1 – Nginx en EC2 Pública

## Descripció

Desplega la infraestructura de xarxa base (VPC, subredes, IGW, NAT Gateway) i una instància EC2 pública amb **Nginx** per validar la connectivitat.

## Recursos creats

| Recurs | Nom | Descripció |
|--------|-----|------------|
| VPC | `wordpress-ha-vpc` | `10.0.0.0/16`, DNS habilitat |
| Subredes públiques | `*-public-subnet-1/2` | `10.0.1.0/24`, `10.0.2.0/24` |
| Subredes privades | `*-private-subnet-1/2` | `10.0.10.0/24`, `10.0.20.0/24` |
| Internet Gateway | `*-igw` | Accés a Internet per a subredes públiques |
| NAT Gateway | `*-nat-gw` | Accés a Internet per a subredes privades |
| SG ALB | `*-alb-sg` | HTTP/HTTPS des d'Internet |
| SG EC2 | `*-ec2-sg` | HTTP des de l'ALB + SSH |
| SG RDS | `*-rds-sg` | MySQL 3306 des de EC2 |
| SG EFS | `*-efs-sg` | NFS 2049 des de EC2 |
| EC2 Nginx | `*-nginx-ec2` | `t3.micro`, Amazon Linux 2023 |

## Variables editables

| Variable | Valor per defecte | Descripció |
|----------|------------------|------------|
| `aws_region` | `us-east-1` | Regió AWS |
| `vpc_cidr` | `10.0.0.0/16` | CIDR de la VPC |
| `instance_type` | `t3.micro` | Tipus d'instància EC2 |
| `ami_id` | `ami-0c02fb55731490381` | AMI Amazon Linux 2023 |
| `key_name` | `""` | Key Pair SSH (opcional) |

## Prerequisits

- AWS CLI configurat amb credencials del Learner Lab
- Terraform >= 1.3.0
- Permisos IAM per crear VPC, EC2, SG

## Temps estimat de desplegament

~5-8 minuts (el NAT Gateway tarda ~2 min en estar operatiu)

## Comandes

```bash
# Inicialitzar Terraform
terraform init

# Revisar el pla
terraform plan -var-file=terraform.tfvars

# Desplegar
terraform apply -var-file=terraform.tfvars

# Destruir
terraform destroy -var-file=terraform.tfvars
```

## Outputs importants

Després del `terraform apply`:

```bash
# Obtenir la IP pública de Nginx
terraform output nginx_public_ip

# Obtenir tots els outputs
terraform output
```

## Passos post-desplegament

1. Espera ~2 minuts que el User Data instal·li Nginx
2. Obre un navegador i accedeix a `http://<nginx_public_ip>`
3. Has de veure la pàgina de confirmació "Fase 1 OK"
4. Guarda els IDs dels recursos per a les fases següents:
   - `vpc_id`
   - `public_subnet_ids`
   - `private_subnet_ids`
   - `alb_sg_id`, `ec2_sg_id`, `rds_sg_id`, `efs_sg_id`

## Notes del Learner Lab

- El Learner Lab reseteja les credencials cada ~4h; si el `terraform apply` falla per credencials, actualitza-les al `~/.aws/credentials`
- No cal Key Pair si uses el Session Manager d'AWS (recomanat per Learner Lab)
