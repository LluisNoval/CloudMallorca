# Fase 2 – WordPress + RDS Aurora MySQL

## Descripció

Desplega WordPress en una EC2 privada connectada a un cluster **RDS Aurora MySQL 3.x**, exposat a Internet via un **Application Load Balancer**. La contrasenya de la BD es genera aleatòriament i es guarda a **AWS Secrets Manager**.

## Recursos creats

| Recurs | Nom | Descripció |
|--------|-----|------------|
| RDS Cluster | `wordpress-db` | Aurora MySQL 3.x, subred privada |
| RDS Instance | `*-aurora-writer` | `db.t3.small`, writer node |
| DB Subnet Group | `*-db-subnet-group` | Subredes privades |
| Secrets Manager | `wordpress-ha/rds/master-password` | Credencials RDS |
| EC2 WordPress | `*-wordpress-ec2` | `t3.micro`, subred privada, sense IP pública |
| ALB | `*-alb` | Públic, 2 subnets públiques |
| Target Group | `*-tg` | Health check: `/wp-login.php` |
| ALB Listener | Port 80 | HTTP → Target Group |

## Variables editables

| Variable | Descripció |
|----------|------------|
| `vpc_id` | ID VPC de Fase 1 |
| `public_subnet_ids` | IDs subredes públiques de Fase 1 |
| `private_subnet_ids` | IDs subredes privades de Fase 1 |
| `alb_sg_id` / `ec2_sg_id` / `rds_sg_id` | SGs de Fase 1 |
| `db_name` | Nom BD WordPress (`wordpressdb01`) |
| `db_master_user` | Usuari master RDS (`admin`) |
| `db_instance_class` | Mida instància RDS (`db.t3.small`) |

## Prerequisits

1. **Fase 1 desplegada** – necessites els IDs de VPC, subredes i SGs
2. AWS CLI configurat
3. Terraform >= 1.3.0

## Obtenir valors de Fase 1

```bash
cd ../fase-1-nginx
terraform output
# Copia vpc_id, public_subnet_ids, private_subnet_ids, alb_sg_id, ec2_sg_id, rds_sg_id
# i enganxa'ls al terraform.tfvars d'aquesta fase
```

## Comandes

```bash
terraform init
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
terraform destroy -var-file=terraform.tfvars
```

## Temps estimat de desplegament

~15-20 minuts (RDS Aurora tarda ~10-12 min a estar disponible)

## Outputs importants

```bash
# URL de WordPress via ALB
terraform output alb_url

# Endpoint RDS (per debugar connexió)
terraform output rds_cluster_endpoint

# ARN del secret (credencials BD)
terraform output db_secret_arn
```

## Passos post-desplegament

1. Accedeix a `http://<alb_dns_name>` des del navegador
2. Segueix l'assistent d'instal·lació de WordPress
3. Comprova que el health check de l'ALB marca la instància com `healthy`

### Obtenir contrasenya de la BD (si cal)

```bash
aws secretsmanager get-secret-value \
  --secret-id "wordpress-ha/rds/master-password" \
  --query SecretString \
  --output text | python3 -m json.tool
```

## Notes

- La contrasenya de RDS es genera amb `random_password` i mai apareix en el codi
- La instància EC2 no té IP pública; accedeix via ALB o Session Manager
- El `skip_final_snapshot = true` és adequat per a Learner Lab (no per a producció)
