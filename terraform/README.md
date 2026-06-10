# WordPress HA a AWS – Terraform (Learner Lab)

Infraestructura WordPress d'**Alta Disponibilitat** desplegada a AWS amb Terraform, dissenyada per al Learner Lab d'AWS Academy.

## Arquitectura

```
                        ┌─────────────────────────────────────────────┐
                        │                   AWS (us-east-1)            │
                        │                                             │
Internet ──────────────▶│  [ALB]  ─────────────────────────────────┐  │
                        │    │                                      │  │
                        │    ├──▶ [EC2 WP – AZ-a]  ←── ASG         │  │
                        │    │    (subred privada)                  │  │
                        │    └──▶ [EC2 WP – AZ-b]  ←── ASG         │  │
                        │         (subred privada)                  │  │
                        │              │                            │  │
                        │              ▼                            │  │
                        │    [Aurora Writer AZ-a]                   │  │
                        │    [Aurora Reader  AZ-b]  ◀── Multi-AZ   │  │
                        │                                           │  │
                        └───────────────────────────────────────────┘  │
```

## Fases de desplegament

| Fase | Directori | Descripció | Temps |
|------|-----------|------------|-------|
| 1 | `fase-1-nginx/` | VPC, subredes, SGs, Nginx en EC2 pública | ~8 min |
| 2 | `fase-2-wordpress-rds/` | WordPress + RDS Aurora + ALB | ~20 min |
| 5 | `fase-5-autoscaling/` | ASG, Scaling Policies, Aurora Multi-AZ | ~15 min |

## Prerequisits

### 1. Instal·lar Terraform

```bash
# macOS (Homebrew)
brew tap hashicorp/tap
brew install hashicorp/tap/terraform

# Linux (Ubuntu/Debian)
wget -O- https://apt.releases.hashicorp.com/gpg | gpg --dearmor | \
  sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
  https://apt.releases.hashicorp.com $(lsb_release -cs) main" | \
  sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install terraform

# Windows (Chocolatey)
choco install terraform

# Verificar
terraform version   # Ha de ser >= 1.3.0
```

### 2. Instal·lar AWS CLI

```bash
# macOS
brew install awscli

# Linux
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
unzip awscliv2.zip && sudo ./aws/install

# Verificar
aws --version
```

### 3. Configurar credencials del Learner Lab

Al Learner Lab d'AWS Academy:
1. Obre el Learner Lab i fes clic a **"AWS Details"**
2. Fes clic a **"Show"** sota *AWS CLI*
3. Copia les credencials i enganxa-les a `~/.aws/credentials`:

```ini
[default]
aws_access_key_id     = ASIA...
aws_secret_access_key = ...
aws_session_token     = ...
```

> ⚠️ Les credencials del Learner Lab expiren cada ~4 hores. Si Terraform falla per autenticació, actualitza el fitxer `credentials`.

## Desplegament pas a pas

### FASE 1 – VPC + Nginx

```bash
cd fase-1-nginx

# 1. Inicialitzar Terraform (baixa providers)
terraform init

# 2. Revisar el pla d'execució
terraform plan -var-file=terraform.tfvars

# 3. Desplegar
terraform apply -var-file=terraform.tfvars

# 4. Guardar els outputs (necessaris per a Fase 2)
terraform output
```

Verifica: `http://<nginx_public_ip>` → has de veure la pàgina de Nginx.

---

### FASE 2 – WordPress + RDS Aurora

```bash
# 1. Copiar els outputs de Fase 1 al terraform.tfvars de Fase 2
#    (vpc_id, public_subnet_ids, private_subnet_ids, *_sg_id)

cd ../fase-2-wordpress-rds

terraform init
terraform plan  -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars

terraform output alb_url   # URL de WordPress
```

Verifica: `http://<alb_dns_name>` → assistent d'instal·lació de WordPress.

---

### FASE 5 – Auto Scaling + Alta Disponibilitat

```bash
# 1. Copiar outputs de Fase 1 i Fase 2 al terraform.tfvars de Fase 5

cd ../fase-5-autoscaling

terraform init
terraform plan  -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars

terraform output wordpress_url       # URL final
terraform output rds_multi_az_status # Estat Aurora Multi-AZ
```

---

## Destruir la infraestructura

Destrueix en ordre invers per evitar dependències:

```bash
# 1. Fase 5
cd fase-5-autoscaling
terraform destroy -var-file=terraform.tfvars

# 2. Fase 2
cd ../fase-2-wordpress-rds
terraform destroy -var-file=terraform.tfvars

# 3. Fase 1
cd ../fase-1-nginx
terraform destroy -var-file=terraform.tfvars
```

## Comandos Terraform útils

```bash
# Veure l'estat actual
terraform show

# Llistar tots els recursos
terraform state list

# Veure un recurs específic
terraform state show aws_rds_cluster.wordpress

# Formatejar fitxers .tf
terraform fmt -recursive

# Validar sintaxi
terraform validate

# Refrescar l'estat des d'AWS
terraform refresh -var-file=terraform.tfvars

# Destruir un recurs concret
terraform destroy -target=aws_instance.nginx -var-file=terraform.tfvars
```

## Estructura de fitxers

```
terraform/
├── README.md                    ← Aquest fitxer
├── common/
│   ├── variables.tf             ← Variables globals compartides
│   ├── outputs.tf
│   └── terraform.tfvars
│
├── fase-1-nginx/
│   ├── main.tf                  ← VPC, subredes, IGW, NAT, SGs, EC2+Nginx
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars
│   └── README.md
│
├── fase-2-wordpress-rds/
│   ├── main.tf                  ← RDS Aurora, EC2 WordPress, ALB, TG
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars
│   ├── userdata-wordpress.sh.tpl
│   └── README.md
│
└── fase-5-autoscaling/
    ├── main.tf                  ← ASG, Launch Template, Scaling, Aurora Reader
    ├── variables.tf
    ├── outputs.tf
    ├── terraform.tfvars
    ├── userdata-asg-wordpress.sh.tpl
    └── README.md
```

## Seguretat

- Les contrasenyes de BD es generen amb `random_password` i es guarden a **AWS Secrets Manager**
- Les instàncies EC2 mai tenen IP pública (excepte Nginx a Fase 1)
- Accés SSH via **Session Manager** (no cal Key Pair)
- Security Groups segmentats per rol (ALB, EC2, RDS, EFS)

## Costos estimats (Learner Lab)

| Recurs | Aprox/hora |
|--------|-----------|
| EC2 t3.micro × 2 | ~$0.02 |
| RDS db.t3.small × 2 (Multi-AZ) | ~$0.07 |
| ALB | ~$0.02 |
| NAT Gateway | ~$0.045 |
| **Total** | **~$0.14/h** |

> El Learner Lab proporciona crèdits; destrueix la infraestructura quan no la necessitis.
