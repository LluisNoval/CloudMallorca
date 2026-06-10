# Fase 5 – Auto Scaling Group + Alta Disponibilitat

## Descripció

Afegeix **Alta Disponibilitat** a la infraestructura de WordPress:
- **Auto Scaling Group** amb 2 instàncies en 2 AZs (mínim 1, màxim 4)
- **Scaling automàtic** basat en CPU via CloudWatch
- **Aurora Reader** node per a Multi-AZ de la base de dades
- **IAM Role** per accedir a Secrets Manager sense credencials hardcoded

## Recursos creats

| Recurs | Nom | Descripció |
|--------|-----|------------|
| Launch Template | `*-lt-XXXX` | Plantilla d'instàncies WordPress |
| Auto Scaling Group | `*-asg` | 2 AZs, desired=2, min=1, max=4 |
| ASG Policy (out) | `*-scale-out` | +1 instància quan CPU > 70% |
| ASG Policy (in) | `*-scale-in` | -1 instància quan CPU < 30% |
| CloudWatch Alarm | `*-cpu-high` | Dispara scale-out |
| CloudWatch Alarm | `*-cpu-low` | Dispara scale-in |
| RDS Reader | `*-aurora-reader` | Replica Aurora en 2a AZ |
| IAM Role | `*-ec2-role` | Accés a Secrets Manager + SSM |
| Instance Profile | `*-ec2-profile` | Associat al Launch Template |

## Variables editables

| Variable | Valor | Descripció |
|----------|-------|------------|
| `desired_capacity` | `2` | Instàncies normals |
| `min_size` | `1` | Mínim en hores de poca càrrega |
| `max_size` | `4` | Màxim en pics de tràfic |
| `cpu_target_high` | `70` | % CPU per escalar cap amunt |
| `cpu_target_low` | `30` | % CPU per escalar cap avall |
| `scale_out_cooldown` | `300` | Espera entre scale-outs (s) |
| `scale_in_cooldown` | `300` | Espera entre scale-ins (s) |

## Prerequisits

1. **Fase 1 desplegada** (VPC, subredes, SGs)
2. **Fase 2 desplegada** (ALB, Target Group, RDS Aurora)
3. Terraform >= 1.3.0

## Obtenir valors de fases anteriors

```bash
# Fase 1
cd ../fase-1-nginx
terraform output vpc_id
terraform output private_subnet_ids
terraform output ec2_sg_id

# Fase 2
cd ../fase-2-wordpress-rds
terraform output target_group_arn
terraform output alb_dns_name
terraform output rds_cluster_id
terraform output rds_cluster_endpoint
terraform output db_secret_arn
```

## Comandes

```bash
terraform init
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
terraform destroy -var-file=terraform.tfvars
```

## Temps estimat de desplegament

~10-15 minuts (el reader RDS tarda ~8 min)

## Outputs importants

```bash
# Nom de l'ASG
terraform output asg_name

# URL de WordPress
terraform output wordpress_url

# Estat Multi-AZ Aurora
terraform output rds_multi_az_status
```

## Passos post-desplegament

1. Comprova que l'ASG té 2 instàncies `InService`:
   ```bash
   aws autoscaling describe-auto-scaling-groups \
     --auto-scaling-group-names wordpress-ha-asg \
     --query 'AutoScalingGroups[0].Instances[*].{ID:InstanceId,State:LifecycleState,AZ:AvailabilityZone}'
   ```
2. Verifica que el Target Group té les 2 instàncies `healthy`:
   ```bash
   aws elbv2 describe-target-health \
     --target-group-arn <target_group_arn>
   ```
3. Accedeix a `http://<alb_dns_name>` i confirma que WordPress funciona
4. Comprova les alarmes CloudWatch a la consola AWS

## Arquitectura final (Fase 5)

```
Internet
    │
    ▼
[ALB – 2 AZs]
    │
    ├──▶ [EC2 WordPress AZ-a] ──┐
    │                           ├──▶ [Aurora Writer AZ-a]
    └──▶ [EC2 WordPress AZ-b] ──┘          │
              (ASG: 1-4)             [Aurora Reader AZ-b]
```

## Notes Learner Lab

- Si el lab reseteja les credencials, executa `terraform refresh` per sincronitzar l'estat
- El `ignore_changes = [desired_capacity]` evita que Terraform sobreescrigui els canvis manuals de l'ASG
- L'Instance Profile permet accedir a Secrets Manager sense Access Keys al User Data
