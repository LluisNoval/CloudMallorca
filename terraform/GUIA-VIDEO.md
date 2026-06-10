# Guia de Vídeo – Deploy WordPress HA a AWS amb Terraform

**Durada estimada:** 8-12 minuts  
**Nivell:** Intermedi  
**Eines:** Terraform, AWS CLI, PowerShell

---

## INTRODUCCIÓ (0:00 – 0:45)

**Qué explicarem:**
- Hem desplegat WordPress amb Alta Disponibilitat a AWS
- Tot el codi és Terraform: infraestructura com a codi
- 3 fases progressives: xarxa → aplicació → escalat automàtic

**Mostrar a pantalla:**
- Carpeta `terraform/` amb les 3 fases
- El fitxer `deploy-all.ps1`

---

## PART 1 – L'ARQUITECTURA (0:45 – 2:30)

**Explicar el diagrama mentre es dibuixa o mostra:**

```
Internet
    │
    ▼
┌─────────────────────────────────┐
│   Application Load Balancer     │  ← punt d'entrada únic
│   (públic, 2 AZs)               │    wordpress-ha-alb-171179685...
└────────────┬────────────────────┘
             │ distribueix tràfic
     ┌───────┴────────┐
     ▼                ▼
┌─────────┐      ┌─────────┐       ← instàncies privades
│ EC2 WP  │      │ EC2 WP  │         (sense IP pública)
│ Fase 2  │      │ ASG F5  │
│10.0.10  │      │10.0.10  │
└────┬────┘      └────┬────┘
     └────────┬───────┘
              ▼
┌─────────────────────────────────┐
│     Aurora MySQL 8.0 Cluster    │
│  Writer (us-east-1b)            │  ← escriptura
│  Reader (us-east-1a)            │  ← lectura / rèplica
└─────────────────────────────────┘
```

**Punts clau a mencionar:**
- L'usuari SEMPRE entra per l'ALB — mai directament a les EC2
- Les EC2 NO tenen IP pública (estan a subredes privades)
- La BD té 2 nodes: writer i reader en AZs diferents → si cau una AZ, continua funcionant

---

## PART 2 – FASE 1: La xarxa (2:30 – 4:00)

**Mostrar a la consola AWS → VPC:**

**Recursos creats:**
- VPC `10.0.0.0/16`
- 2 subredes **públiques** (ALB, Nginx de prova)
- 2 subredes **privades** (EC2 WordPress, RDS)
- Internet Gateway → entrada d'Internet
- NAT Gateway (`34.199.152.81`) → les instàncies privades surten a Internet però no hi pot entrar ningú

**Mostrar:** EC2 Nginx a `52.90.181.250` (IP pública de la Fase 1)
- Accedir a `http://52.90.181.250` → pàgina de prova Nginx

**Frase clau:**
> "Aquí veiem que Nginx funciona, però és una prova. A la fase 2 passem a WordPress real."

---

## PART 3 – FASE 2: WordPress + Base de dades (4:00 – 6:30)

**Mostrar a la consola AWS:**

### 3.1 RDS Aurora
- Consola → RDS → Clusters → `wordpress-db`
- Mostrar: endpoint writer, engine Aurora MySQL 8.0, subredes privades
- **Seguretat:** contrasenya generada automàticament, guardada a Secrets Manager

### 3.2 Application Load Balancer
- Consola → EC2 → Load Balancers → `wordpress-ha-alb`
- Mostrar: Target Group amb instàncies `healthy`
- Health check: `/wp-login.php`

### 3.3 WordPress funcionant
- Obrir al navegador:
  **`http://wordpress-ha-alb-171179685.us-east-1.elb.amazonaws.com`**
- Mostrar el panell d'administració de WordPress

**Frase clau:**
> "WordPress ja funciona, però si aquesta única instància cau, el servei cau. Per això necessitem la Fase 5."

---

## PART 4 – FASE 5: Alta Disponibilitat (6:30 – 9:00)

**Mostrar a la consola AWS:**

### 4.1 Auto Scaling Group
- Consola → EC2 → Auto Scaling Groups → `wordpress-ha-asg`
- Mostrar: Desired 1, Min 1, Max 4
- **Demostrar:** "Si termino manualment una instància, l'ASG en crea una altra automàticament"

### 4.2 Scaling Policies (CloudWatch)
- Consola → CloudWatch → Alarms
- `wordpress-ha-cpu-high` → CPU > 70% → +1 instància
- `wordpress-ha-cpu-low`  → CPU < 30% → -1 instància

### 4.3 Aurora Multi-AZ
- Tornar a RDS → Cluster Members
- Writer: `wordpress-ha-aurora-writer` (us-east-1b)
- Reader: `wordpress-ha-aurora-reader` (us-east-1a)
- **Si cau us-east-1b, el reader promociona a writer automàticament**

**Frase clau:**
> "Ara si cau una instància o fins i tot una zona sencera d'AWS, WordPress segueix funcionant."

---

## PART 5 – EL CODI TERRAFORM (9:00 – 10:30)

**Mostrar al VS Code o editor:**

### 5.1 Estructura de fitxers
```
terraform/
├── deploy-all.ps1          ← script que ho fa tot automaticament
├── fase-1-nginx/
│   ├── main.tf             ← VPC, subredes, SGs, Nginx
│   └── terraform.tfvars
├── fase-2-wordpress-rds/
│   ├── main.tf             ← RDS, EC2, ALB
│   └── userdata-wordpress.sh.tpl  ← instal·lació WordPress
└── fase-5-autoscaling/
    ├── main.tf             ← ASG, Launch Template, CloudWatch
    └── userdata-asg-wordpress.sh.tpl
```

### 5.2 Seguretat al codi
Mostrar `fase-2-wordpress-rds/main.tf`:
```hcl
# Mai hardcodegem passwords
resource "random_password" "db_master_password" {
  length  = 20
  special = true
}

# Es guarda a Secrets Manager
resource "aws_secretsmanager_secret" "db_password" {
  name = "wordpress-ha/rds/master-password"
}
```

### 5.3 Deploy automàtic
Mostrar `deploy-all.ps1` i explicar el flux:
```
1. Detecta AMI més recent automàticament
2. Desplega Fase 1 → extreu outputs
3. Injecta IDs al tfvars de Fase 2 → desplega Fase 2
4. Injecta IDs al tfvars de Fase 5 → desplega Fase 5
5. Mostra resum final
```

---

## CONCLUSIÓ (10:30 – 11:30)

**Resum del que hem aconseguit:**

| | Sense HA | Amb HA (el nostre deploy) |
|---|---|---|
| Caiguda EC2 | ❌ Servei caigut | ✅ ASG crea instància nova |
| Caiguda AZ | ❌ Servei caigut | ✅ ALB redirigeix a altra AZ |
| Caiguda BD | ❌ Servei caigut | ✅ Reader promociona a Writer |
| Pic de tràfic | ❌ Lent o caigut | ✅ ASG escala automàticament |
| Passwords al codi | ❌ Risc de seguretat | ✅ Secrets Manager |

**Comandes finals a mostrar:**
```powershell
# Deploy complet des de zero
.\deploy-all.ps1

# Destruir tot
.\deploy-all.ps1 -DestroyAll
```

---

## RECURSOS A TENIR OBERTS DURANT EL VÍDEO

| Finestra | Contingut |
|----------|-----------|
| **Navegador tab 1** | WordPress: `http://wordpress-ha-alb-171179685.us-east-1.elb.amazonaws.com` |
| **Navegador tab 2** | AWS Console → EC2 → Auto Scaling Groups |
| **Navegador tab 3** | AWS Console → RDS → Clusters |
| **Navegador tab 4** | AWS Console → CloudWatch → Alarms |
| **Editor** | Carpeta `terraform/` oberta |
| **Terminal** | PowerShell a `C:\...\terraform` |

---

## CONSELLS PER AL VÍDEO

- Gravar la consola AWS en **us-east-1** (N. Virginia)
- Fer zoom als recursos importants (IDs, endpoints)
- Mostrar el `terraform output` de cada fase per veure els valors reals
- Si es vol demostrar l'auto-scaling: executar `stress` a una instància via SSM i mostrar com CloudWatch dispara l'alarma
