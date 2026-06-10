# 🚀 Guia Completa v4.0
## Despliegue WordPress en AWS amb Alta Disponibilitat
### Consola AWS · Pas a pas · Per a principiants

> **Versió 4.0 — Juny 2026**
> Correccions respecte v3: `db.t3.medium` (Aurora MySQL 8 no accepta `db.t3.small`),
> `dnf` consistent a tots els scripts, Aurora Reader a Fase 5, aclariments per a
> Target Group amb instàncies de Fase 2 + ASG, CIDRs reals del VPC Wizard.

---

## 📚 PART 1: Conceptes Bàsics

> 💡 Si ja coneixes AWS, pots saltar directament a la **FASE 1**.

### 1️⃣ EC2 — El teu servidor al núvol

Una EC2 és com un ordinador virtual que AWS posa en marxa per tu. Tu tries quanta CPU, RAM i disc vol tenir, i pagues per hora d'ús. El Free Tier del Learner Lab inclou `t3.micro` gratuïtament.

### 2️⃣ VPC i Subredes — La teva xarxa privada

| Component | Analogia | Descripció tècnica |
|-----------|---------|-------------------|
| **VPC** | El teu edifici d'oficines | Xarxa privada aïllada a AWS (bloc CIDR: `10.0.0.0/16`) |
| **Subred Pública** | Planta baixa amb porta al carrer | Té accés directe a Internet (ALB, Nginx de prova) |
| **Subred Privada** | Plantes superiors sense porta al carrer | Sense accés directe a Internet (EC2 WordPress, RDS) |
| **Internet Gateway** | La porta principal de l'edifici | Connecta la VPC amb Internet |
| **NAT Gateway** | Caixista que sortint comprà coses | Les EC2 privades poden baixar paquets però ningú de fora hi pot entrar |

### 3️⃣ Security Groups — El tallafoc de cada recurs

Un Security Group (SG) és com un porter personal de cada recurs. Dius exactament qui pot entrar i per on. En aquesta pràctica en creem 4:

| SG | Qui pot entrar | Per a |
|----|---------------|-------|
| **alb-sg** | Qualsevol d'Internet (port 80/443) | L'ALB (Load Balancer) |
| **ec2-sg** | Només l'ALB (port 80) + tu via SSH | Les EC2 WordPress |
| **rds-sg** | Només les EC2 (port 3306 MySQL) | La base de dades |
| **efs-sg** | Només les EC2 (port 2049 NFS) | L'emmagatzematge compartit |

### 4️⃣ RDS Aurora — Base de dades gestionada

Aurora MySQL és una base de dades que AWS gestiona per tu: backups automàtics, actualitzacions, recuperació davant fallades. És compatible amb WordPress i suporta Multi-AZ (còpia en una 2a zona per si cau la primera).

### 5️⃣ ALB + ASG — Alta Disponibilitat

- **ALB (Application Load Balancer)**: Rep el tràfic d'Internet i el reparteix entre diverses EC2. Si una EC2 cau, l'ALB deixa d'enviar-li tràfic.
- **ASG (Auto Scaling Group)**: Gestiona un conjunt d'EC2 automàticament. Si una EC2 cau, l'ASG en crea una de nova. Si hi ha molta càrrega, afegeix instàncies. Si la càrrega baixa, les elimina.

---

## 🔵 FASE 1: Nginx en EC2 Pública

**Objectiu**: Crear la xarxa base i verificar que una EC2 pública amb Nginx és accessible des d'Internet.

**Temps estimat**: 15-20 minuts

---

### PAS 1: Crear la VPC (tot en un sol pas amb el Wizard)

El Wizard "VPC and more" crea automàticament la VPC, les 4 subredes, l'Internet Gateway, el NAT Gateway i les taules de rutes. Molt més ràpid que fer-ho manualment.

#### Pas 1.1: Obrir el Wizard

1. Barra de cerca superior → escriu **VPC** → clica **VPC**
2. Clica el botó taronja **"Create VPC"**
3. A dalt de tot, selecciona **"VPC and more"** (⚠️ no "VPC only")

#### Pas 1.2: Configurar la VPC

| Camp | Valor | Per què |
|------|-------|---------|
| Name tag auto-generation | `vpc-lab-ha` | Nom base per a tots els recursos |
| IPv4 CIDR block | `10.0.0.0/16` | 65.536 IPs disponibles per als teus recursos |
| Number of Availability Zones | **2** | Alta disponibilitat en 2 zones físiques |
| Number of public subnets | **2** | Una pública per AZ (per a l'ALB) |
| Number of private subnets | **2** | Una privada per AZ (per a EC2 i RDS) |
| NAT gateways | **In 1 AZ** | ⚠️ Obligatori — les EC2 privades el necessiten per instal·lar paquets |
| VPC endpoints | **None** | No cal per a aquesta pràctica |

> ⚠️ **El NAT Gateway costa ~$0.045/hora.** Per a un lab de 2-3h el cost és inferior a **$0.15**. Sense ell, les EC2 privades no podran descarregar WordPress ni PHP.

4. Clica **"Create VPC"**
5. Espera fins que tots els recursos surtin amb ✅ (pot tardar 2-3 minuts)

> 📝 **Anota els CIDRs reals**: El Wizard assigna CIDRs automàticament, normalment:
> - Públiques: `10.0.0.0/20` i `10.0.16.0/20`
> - Privades: `10.0.128.0/20` i `10.0.144.0/20`
>
> Els veuràs a **VPC → Subnets**. Els necessitaràs al Pas 4.0.

#### Pas 1.3: Activar IP pública automàtica a les subredes públiques

Per defecte, les subredes públiques del Wizard no assignen IP pública automàticament. Cal activar-ho:

6. **VPC Dashboard** → **Subnets**
7. Selecciona `vpc-lab-ha-subnet-public1-us-east-1a`
8. Clica **Actions** → **Edit subnet settings**
9. Activa ☑ **"Enable auto-assign public IPv4 address"** → **Save**
10. Repeteix els passos 7-9 per a `vpc-lab-ha-subnet-public2-us-east-1b`

✅ **PAS 1 COMPLETAT — VPC creada amb 2 subredes públiques i 2 privades!**

---

### PAS 2: Crear els 4 Security Groups

Creem tots els SGs ara perquè els necessitarem a cada fase. Ves a **EC2 Dashboard** → **Security Groups** → **"Create security group"**.

> 💡 **Truc**: A "Source" dels Inbound Rules, pots escriure el nom d'un altre SG (p.ex. `alb-sg`) i seleccionar-lo directament. Això significa "permet tràfic que ve d'instàncies amb aquest SG".

#### SG 1: alb-sg

| Camp | Valor |
|------|-------|
| Security group name | `alb-sg` |
| Description | `ALB - HTTP HTTPS from Internet` |
| VPC | `vpc-lab-ha` |
| Inbound rule 1 | Type: HTTP \| Port: 80 \| Source: `0.0.0.0/0` |
| Inbound rule 2 | Type: HTTPS \| Port: 443 \| Source: `0.0.0.0/0` |
| Outbound | All traffic (per defecte, no canviar) |

#### SG 2: ec2-sg

| Camp | Valor |
|------|-------|
| Security group name | `ec2-sg` |
| Description | `EC2 WordPress - HTTP from ALB SSH from MyIP` |
| VPC | `vpc-lab-ha` |
| Inbound rule 1 | Type: HTTP \| Port: 80 \| Source: **`alb-sg`** ⭐ (selecciona el SG, no 0.0.0.0/0) |
| Inbound rule 2 | Type: SSH \| Port: 22 \| Source: **My IP** (AWS ho posa automàticament) |
| Outbound | All traffic (per defecte) |

> ⚠️ **Fase 1 excepció**: Per accedir a la EC2 de Fase 1 directament per IP (sense ALB), afegeix temporalment una 3a regla: HTTP / 0.0.0.0/0. La pots eliminar a la Fase 2.

#### SG 3: rds-sg

| Camp | Valor |
|------|-------|
| Security group name | `rds-sg` |
| Description | `RDS Aurora - MySQL from EC2 only` |
| VPC | `vpc-lab-ha` |
| Inbound rule | Type: MySQL/Aurora \| Port: 3306 \| Source: **`ec2-sg`** ⭐ |
| Outbound | All traffic (per defecte) |

#### SG 4: efs-sg

| Camp | Valor |
|------|-------|
| Security group name | `efs-sg` |
| Description | `EFS - NFS from EC2 only` |
| VPC | `vpc-lab-ha` |
| Inbound rule | Type: NFS \| Port: 2049 \| Source: **`ec2-sg`** ⭐ |
| Outbound | All traffic (per defecte) |

✅ **PAS 2 COMPLETAT — 4 Security Groups creats!**

---

### PAS 3: Crear la EC2 amb Nginx (subxarxa pública)

**Objectiu Fase 1**: Una EC2 accessible directament per IP pública, servint una pàgina de prova amb Nginx.

#### Pas 3.1: Llançar la instància

**EC2 Dashboard** → **"Launch Instances"**

| Camp | Valor |
|------|-------|
| Name | `web-server-fase1` |
| AMI | **Amazon Linux 2023** (la primera de la llista, etiquetada "Free tier eligible") |
| Instance type | `t3.micro` |
| Key pair | `vockey` (o el que tinguis disponible al Learner Lab) |
| VPC | `vpc-lab-ha` |
| Subnet | `vpc-lab-ha-subnet-public1-us-east-1a` ⭐ **PÚBLICA** |
| Auto-assign public IP | **Enable** ⭐ |
| Security Group | `ec2-sg` |

#### Pas 3.2: Afegir el User Data (instal·lació automàtica de Nginx)

A la secció **"Advanced details"**, al final de la pàgina, busca **"User data"** i enganxa:

```bash
#!/bin/bash
# Fase 1 — Nginx en EC2 pública
dnf update -y
dnf install -y nginx

# ⭐ Amazon Linux 2023: la carpeta web de Nginx és /usr/share/nginx/html/
cat > /usr/share/nginx/html/index.html << 'EOF'
<!DOCTYPE html>
<html>
<head><title>Fase 1 - Nginx OK</title></head>
<body style="font-family:Arial; background:#1a1a2e; color:white; text-align:center; padding:50px">
  <h1>✅ Nginx Funcionant — Fase 1</h1>
  <p>Hostname: HOSTNAME_PLACEHOLDER</p>
  <p>VPC: vpc-lab-ha | Subxarxa: PÚBLICA</p>
</body>
</html>
EOF

# Substituir el placeholder pel hostname real
sed -i "s/HOSTNAME_PLACEHOLDER/$(hostname)/" /usr/share/nginx/html/index.html

systemctl enable nginx
systemctl start nginx
```

> ⚠️ **Atenció a la ruta**: A Amazon Linux 2023, Nginx serveix des de `/usr/share/nginx/html/`, **NO** des de `/var/www/html/`. Si escrius a la ruta incorrecta, veuràs la pàgina per defecte "Welcome to nginx!" en lloc de la pàgina personalitzada.

11. Clica **"Launch instance"**

#### Pas 3.3: Verificar que funciona

12. **EC2 Dashboard** → **Instances** → selecciona `web-server-fase1`
13. Espera fins que: **Instance state: Running** + **Status checks: 2/2 checks passed** (~2-3 minuts)
14. Copia la **Public IPv4 address**
15. Obre al navegador: `http://xxx.xxx.xxx.xxx`

✅ **Hauries de veure la pàgina blava amb "Nginx Funcionant — Fase 1"**

> ❌ Si veus "Welcome to nginx!": la ruta del User Data era incorrecta. Connecta via **EC2 Instance Connect** (EC2 → Connect → EC2 Instance Connect → Connect) i executa manualment el bloc de codi del Pas 3.2.

✅ **FASE 1 COMPLETADA** — EC2 pública amb Nginx funcionant.

---

## 💾 FASE 2: WordPress + RDS Aurora

**Objectiu**: WordPress en una EC2 privada (sense IP pública) connectat a Aurora MySQL, accessible des d'Internet a través d'un Load Balancer.

**Temps estimat**: 25-35 minuts (RDS tarda ~10 minuts)

**Arquitectura**:
```
Internet → ALB (subxarxa pública) → EC2 WordPress (subxarxa privada) → RDS Aurora (subxarxa privada)
```

---

### PAS 4: Crear el DB Subnet Group

> ⚠️ **Fes aquest pas ABANS de crear la RDS.** AWS requereix que la base de dades estigui en un "DB Subnet Group" que agrupa les subredes on pot residir. Ha de ser de subredes **privades**.

#### Pas 4.1: Accedir a RDS Subnet Groups

1. Barra de cerca → **RDS**
2. Menú esquerre → **Subnet groups**
3. Clica **"Create DB subnet group"**

#### Pas 4.2: Configurar el Subnet Group

| Camp | Valor |
|------|-------|
| Name | `rds-private-subnet-group` |
| Description | `Subredes privades per a WordPress RDS` |
| VPC | `vpc-lab-ha` |

#### Pas 4.3: Seleccionar les subredes PRIVADES

A la secció **"Add subnets"**, selecciona les **2 subredes PRIVADES** (les que NO tenen "public" al nom):

| Zona | Nom de la subred | CIDR aproximat |
|------|-----------------|----------------|
| us-east-1a | `vpc-lab-ha-subnet-private1-us-east-1a` | `10.0.128.0/20` |
| us-east-1b | `vpc-lab-ha-subnet-private2-us-east-1b` | `10.0.144.0/20` |

> 💡 El CIDR exacte el pots veure a **VPC → Subnets**. Assegura't que les seleccionades tinguen "private" al nom.

✅ Verifica: **NOMÉS** les 2 privades seleccionades. Les públiques **NO**.

4. Clica **"Create"**

✅ **PAS 4 COMPLETAT — DB Subnet Group creat!**

---

### PAS 5: Crear la RDS Aurora MySQL

**EC2 Dashboard** → Canvia a **RDS** → **"Create database"**

#### Pas 5.1: Configuració del motor

| Camp | Valor |
|------|-------|
| Creation method | **Standard create** |
| Engine type | **Aurora (MySQL Compatible)** |
| Engine version | **Aurora MySQL 3.x** (compatible MySQL 8.0) ⭐ Tria la versió 3.x, NO la 2.x |
| Template | **Dev/Test** |

#### Pas 5.2: Configuració del cluster

| Camp | Valor |
|------|-------|
| DB cluster identifier | `wordpress-db` |
| Master username | `admin` |
| Master password | `Sup3rins3gura!` (guarda-la! La necessitaràs al Pas 6) |
| Confirm password | `Sup3rins3gura!` |

#### Pas 5.3: Instància i xarxa

| Camp | Valor |
|------|-------|
| Instance class | **`db.t3.medium`** ⭐ |
| Multi-AZ deployment | **Don't create an Aurora Replica** (ho activem a Fase 5) |
| VPC | `vpc-lab-ha` |
| DB Subnet Group | `rds-private-subnet-group` ⭐ (la que vam crear al Pas 4) |
| Public access | **No** ⭐ |
| VPC Security Group | Elimina "default" i afegeix **`rds-sg`** |
| Availability Zone | No preference |

> ⚠️ **CRÍITIC: `db.t3.medium`, NO `db.t3.small`**
> Aurora MySQL versió 3.x (MySQL 8.0) **no suporta** `db.t3.small`. Si tries usar `db.t3.small`, AWS et donarà un error i no podrà crear la instància. La mida mínima suportada és **`db.t3.medium`**.

#### Pas 5.4: Opcions addicionals

Desplega la secció **"Additional configuration"**:

| Camp | Valor |
|------|-------|
| Initial database name | `wordpressdb01` |
| Backup retention period | 1 day |
| Deletion protection | ❌ Desactiva (per poder esborrar al final del lab) |

5. Clica **"Create database"**
6. ⏳ **Espera ~10-12 minuts** fins que l'estat sigui **"Available"**

#### Pas 5.5: Anotar l'endpoint ⭐

7. **RDS** → **Databases** → `wordpress-db` → pestanya **"Connectivity & security"**
8. A la secció **"Endpoints"**, copia l'endpoint de tipus **"Writer"**:
   - Format: `wordpress-db.cluster-xxxxxxxxxxxx.us-east-1.rds.amazonaws.com`
9. 📝 **Guarda aquest endpoint** — el necessitaràs al Pas 6.2

✅ **PAS 5 COMPLETAT — RDS Aurora MySQL disponible!**

---

### PAS 6: Crear la EC2 WordPress (subxarxa privada)

#### Pas 6.1: Configuració de la instància

**EC2 Dashboard** → **"Launch Instances"**

| Camp | Valor |
|------|-------|
| Name | `web-wordpress-1a` |
| AMI | **Amazon Linux 2023** |
| Instance type | `t3.micro` |
| Key pair | `vockey` |
| VPC | `vpc-lab-ha` |
| Subnet | `vpc-lab-ha-subnet-private1-us-east-1a` ⭐ **PRIVADA** |
| Auto-assign public IP | **Disable** ⭐ (cap IP pública — l'accés és via ALB) |
| Security Group | `ec2-sg` |

#### Pas 6.2: User Data — WordPress complet

A **"Advanced details"** → **"User data"**, enganxa el següent script.

> ⚠️ **ABANS d'enganxar**: substitueix `ENDPOINT_RDS_AQUI` per l'endpoint copiat al Pas 5.5.

```bash
#!/bin/bash
# ═══════════════════════════════════════════════════════
# WordPress All-in-One — Amazon Linux 2023 + Apache
# ⭐ Substitueix ENDPOINT_RDS_AQUI per l'endpoint de RDS
# ═══════════════════════════════════════════════════════

DB_NAME="wordpressdb01"
DB_USER="admin"
DB_PASS="Sup3rins3gura!"
DB_HOST="ENDPOINT_RDS_AQUI"   # <-- CANVIA AIXÒ!

# Actualitzar sistema
dnf update -y

# Instal·lar Apache, PHP i extensions per WordPress
dnf install -y httpd php php-mysqlnd php-json php-gd php-mbstring \
  php-xml php-curl php-zip php-bcmath php-intl wget

# Habilitar i iniciar Apache
systemctl enable httpd
systemctl start httpd

# Descarregar WordPress
cd /var/www/html
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz --strip-components=1
rm latest.tar.gz
chown -R apache:apache /var/www/html

# Configurar wp-config.php
cp wp-config-sample.php wp-config.php
sed -i "s/database_name_here/${DB_NAME}/" wp-config.php
sed -i "s/username_here/${DB_USER}/"      wp-config.php
sed -i "s/password_here/${DB_PASS}/"      wp-config.php
sed -i "s/localhost/${DB_HOST}/"          wp-config.php

# Fix per a l'ALB (URLs correctes darrere proxy)
cat >> wp-config.php << 'WPFIX'
if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) &&
    $_SERVER['HTTP_X_FORWARDED_PROTO'] == 'https') {
    $_SERVER['HTTPS'] = 'on';
}
define('WP_HOME',    'http://' . $_SERVER['HTTP_HOST']);
define('WP_SITEURL', 'http://' . $_SERVER['HTTP_HOST']);
WPFIX

chown apache:apache wp-config.php

# .htaccess per a permalinks de WordPress
cat > /var/www/html/.htaccess << 'HTACCESS'
# BEGIN WordPress
<IfModule mod_rewrite.c>
RewriteEngine On
RewriteBase /
RewriteRule ^index\.php$ - [L]
RewriteCond %{REQUEST_FILENAME} !-f
RewriteCond %{REQUEST_FILENAME} !-d
RewriteRule . /index.php [L]
</IfModule>
# END WordPress
HTACCESS

# Activar mod_rewrite a Apache
sed -i 's/AllowOverride None/AllowOverride All/g' /etc/httpd/conf/httpd.conf
systemctl restart httpd
```

10. Clica **"Launch instance"**
11. ⏳ Espera ~3-5 minuts que el User Data acabi d'instal·lar WordPress

---

### PAS 7: Crear el Target Group i l'ALB

Com la EC2 no té IP pública, necessitem un ALB per accedir-hi. El mateix ALB s'usarà a la Fase 5.

#### Pas 7.1: Crear el Target Group (primer)

**EC2 Dashboard** → menú esquerre → **"Target Groups"** → **"Create target group"**

| Camp | Valor |
|------|-------|
| Target type | **Instances** |
| Target group name | `tg-wordpress-http` |
| Protocol / Port | HTTP / 80 |
| VPC | `vpc-lab-ha` |
| Health check protocol | HTTP |
| Health check path | `/wp-login.php` |

Clica **"Next"** → a la secció **"Register targets"**:
- Selecciona `web-wordpress-1a` → clica **"Include as pending below"**
- Verifica que apareix a la llista amb port 80

Clica **"Create target group"**

> ℹ️ **L'estat inicial serà "Initial" o "Unhealthy"** — és normal. El health check comprova `/wp-login.php` que no existirà fins que completis l'assistent d'instal·lació de WordPress (Pas 7.4). Passarà a "Healthy" després de la instal·lació.

#### Pas 7.2: Crear l'ALB

**EC2 Dashboard** → **"Load Balancers"** → **"Create load balancer"** → **"Application Load Balancer"** → **"Create"**

| Camp | Valor |
|------|-------|
| Name | `alb-wordpress-ha` |
| Scheme | **Internet-facing** |
| IP address type | IPv4 |
| VPC | `vpc-lab-ha` |
| Subnets | ⭐ Selecciona les **2 públiques**: `subnet-public1-us-east-1a` + `subnet-public2-us-east-1b` |
| Security groups | Elimina "default" i afegeix **`alb-sg`** |
| Listener HTTP:80 | Forward to: `tg-wordpress-http` |

Clica **"Create load balancer"**

⏳ Espera ~2 minuts fins que l'estat sigui **"Active"**

#### Pas 7.3: Obtenir el DNS de l'ALB

12. **Load Balancers** → `alb-wordpress-ha` → copia el **DNS name**
    - Format: `alb-wordpress-ha-xxxxxxxxxx.us-east-1.elb.amazonaws.com`
13. 📝 **Guarda aquest DNS** — és la URL de WordPress per sempre

#### Pas 7.4: Completar la instal·lació de WordPress

14. Obre al navegador: `http://alb-wordpress-ha-xxxx.us-east-1.elb.amazonaws.com`
15. Hauries de veure el **wizard d'instal·lació de WordPress**
16. Omple:
    - Idioma → **Català** (o el que vulguis)
    - Nom del lloc → `WordPress HA Lab`
    - Nom d'usuari → `wpadmin` (o el que vulguis)
    - Contrasenya → genera'n una (guarda-la!)
    - Correu → el teu
17. Clica **"Instal·la WordPress"**
18. Inicia sessió → veuràs el panell d'administració (`/wp-admin`)

> ✅ Ara les EC2 al Target Group haurien de passar a **"Healthy"** en 1-2 minuts.

✅ **FASE 2 COMPLETADA**

WordPress instal·lat i accessible via ALB. La RDS Aurora emmagatzema les dades.

📝 **Guarda el DNS de l'ALB** — el reutilitzaràs a la Fase 5.

---

## 🔄 FASE 5: Auto Scaling Group + Alta Disponibilitat

**Objectiu**: El tràfic es distribueix entre múltiples EC2 en 2 zones. Si una EC2 cau, l'ASG en crea una de nova automàticament.

**Temps estimat**: 15-20 minuts

**Arquitectura final**:
```
Internet
    ↓
ALB (2 zones públiques)
    ↓              ↓
EC2 WP AZ-a    EC2 WP AZ-b    ← ASG gestiona automàticament
    ↓              ↓
Aurora Writer (AZ-b) ←→ Aurora Reader (AZ-a)  ← Multi-AZ
```

---

### PAS 8: Crear el Launch Template

Un Launch Template és la "recepta" que l'ASG usarà per crear noves EC2. Ha de contenir exactament la mateixa configuració que la EC2 de la Fase 2.

**EC2 Dashboard** → **"Launch Templates"** → **"Create launch template"**

| Camp | Valor |
|------|-------|
| Launch template name | `lt-wordpress-ha` |
| Description | `WordPress HA - Fase 5` |
| AMI | **Amazon Linux 2023** (mateixa que Fase 2) |
| Instance type | `t3.micro` |
| Key pair | `vockey` |
| Security Group | `ec2-sg` |

A **"Advanced details"** → **"User data"**: enganxa el **mateix script del Pas 6.2** amb l'endpoint de RDS ja substituit.

> ⚠️ **El User Data del Launch Template ha de tenir `DB_HOST` ja configurat** amb l'endpoint real de RDS. Si el deixes com `ENDPOINT_RDS_AQUI`, totes les EC2 noves que crei l'ASG no podran connectar-se a la BD.

Clica **"Create launch template"**

✅ **PAS 8 COMPLETAT — Launch Template creat!**

---

### PAS 9: Crear l'Auto Scaling Group

**EC2 Dashboard** → **"Auto Scaling Groups"** → **"Create Auto Scaling group"**

#### Pas 9.1: Seleccionar el Launch Template

| Camp | Valor |
|------|-------|
| Auto Scaling group name | `asg-wordpress-ha` |
| Launch template | `lt-wordpress-ha` |

Clica **"Next"**

#### Pas 9.2: Xarxa (2 zones!)

| Camp | Valor |
|------|-------|
| VPC | `vpc-lab-ha` |
| Subnets | ⭐ Selecciona les **2 PRIVADES**: `subnet-private1-us-east-1a` + `subnet-private2-us-east-1b` |

Clica **"Next"**

#### Pas 9.3: Integrar amb el Load Balancer existent

| Camp | Valor |
|------|-------|
| Load balancing | **Attach to an existing load balancer** |
| Existing load balancer target groups | `tg-wordpress-http` ⭐ (el mateix de la Fase 2) |
| Health checks | ☑ **Turn on Elastic Load Balancing health checks** |
| Health check grace period | **300 seconds** (deixa 5 min perquè WordPress s'iniciï) |

Clica **"Next"**

#### Pas 9.4: Mida del grup i escalat

| Camp | Valor |
|------|-------|
| Desired capacity | **2** (sempre 2 EC2 en execució) |
| Minimum capacity | **1** |
| Maximum capacity | **4** |
| Automatic scaling | **Target tracking scaling policy** |
| Metric type | Average CPU utilization |
| Target value | **70** (afegeix instàncies si la CPU supera el 70%) |

Clica **"Next"** → **"Next"** → **"Create Auto Scaling group"**

#### Pas 9.5: Verificar que l'ASG crea les EC2

19. **Auto Scaling Groups** → `asg-wordpress-ha` → pestanya **"Activity"**
    - Hauries de veure entrades "Launching a new EC2 instance"
20. **EC2 Dashboard** → **Instances**: apareixeran 2 noves EC2 creades per l'ASG
21. **Target Groups** → `tg-wordpress-http` → **"Targets"**:
    - Veuràs **3 instàncies**: la de Fase 2 (`web-wordpress-1a`) + les 2 noves de l'ASG
    - Espera que les 2 noves passin a **"Healthy"** (~5 minuts)

> ℹ️ **Per què hi ha 3 instàncies al Target Group?**
> La `web-wordpress-1a` de la Fase 2 segueix registrada. L'ASG afegeix les seves 2 noves instàncies. Les 3 serviran tràfic. Si vols que l'ASG gestioni tot, pots deregistrar manualment `web-wordpress-1a` del Target Group (però no és necessari per al lab).

✅ **PAS 9 COMPLETAT — ASG creat amb 2 EC2 en 2 AZs!**

---

### PAS 10: Afegir Aurora Reader (Multi-AZ Base de Dades)

Afegim un node "reader" a Aurora en una 2a zona. Si el writer (zona a) cau, el reader (zona b) es promou automàticament a writer.

#### Pas 10.1: Afegir el Reader Node

1. **RDS** → **Databases** → selecciona `wordpress-db` (el cluster, no la instància)
2. Menú **"Actions"** → **"Add reader"**
3. Configura:

| Camp | Valor |
|------|-------|
| DB instance identifier | `wordpress-db-reader` |
| Instance class | `db.t3.medium` |
| Availability Zone | **us-east-1b** (diferent de la zona del writer) |

4. Clica **"Add reader"**
5. ⏳ Espera ~8-10 minuts fins que la nova instància estigui **"Available"**

#### Pas 10.2: Verificar Multi-AZ

6. **RDS** → **Databases** → `wordpress-db`
7. A la secció **"DB cluster members"** hauries de veure:
   - ✅ `wordpress-ha-aurora-writer` → **Writer** → `us-east-1a`
   - ✅ `wordpress-db-reader` → **Reader** → `us-east-1b`

✅ **PAS 10 COMPLETAT — Aurora Multi-AZ actiu!**

---

### PAS 11: Test Final d'Alta Disponibilitat

#### Pas 11.1: Verificar que WordPress segueix funcionant

22. Obre: `http://alb-wordpress-ha-xxxx.us-east-1.elb.amazonaws.com`
23. WordPress hauria de funcionar normalment

#### Pas 11.2: Provar la resiliència — Terminar una EC2

24. **EC2 Dashboard** → **Instances** → selecciona **una** de les EC2 creades per l'ASG (no `web-wordpress-1a`)
25. **Actions** → **Instance State** → **"Terminate instance"** → confirma
26. Actualitza el navegador → **WordPress segueix funcionant** (l'ALB redirigeix a les altres EC2)
27. Espera ~2 minuts → **Auto Scaling Groups** → `asg-wordpress-ha` → **Activity**
28. Hauries de veure "Launching a new EC2 instance" — l'ASG ha detectat que té menys de 2 EC2 i en crea una de nova automàticament

✅ **FASE 5 COMPLETADA — Alta Disponibilitat funcionant!**

---

## 🏆 Resum de l'Arquitectura Final

| Component | Nom | Detall |
|-----------|-----|--------|
| **VPC** | `vpc-lab-ha` | `10.0.0.0/16` · 2 AZs |
| **Subnet pública 1** | `subnet-public1-us-east-1a` | ~`10.0.0.0/20` · us-east-1a |
| **Subnet pública 2** | `subnet-public2-us-east-1b` | ~`10.0.16.0/20` · us-east-1b |
| **Subnet privada 1** | `subnet-private1-us-east-1a` | ~`10.0.128.0/20` · us-east-1a |
| **Subnet privada 2** | `subnet-private2-us-east-1b` | ~`10.0.144.0/20` · us-east-1b |
| **NAT Gateway** | `nat-vpc-lab-ha` | Sortida a Internet per a EC2 privades |
| **SG ALB** | `alb-sg` | HTTP/HTTPS des d'Internet |
| **SG EC2** | `ec2-sg` | HTTP des de alb-sg + SSH des de MyIP |
| **SG RDS** | `rds-sg` | MySQL 3306 des de ec2-sg |
| **SG EFS** | `efs-sg` | NFS 2049 des de ec2-sg |
| **DB Subnet Group** | `rds-private-subnet-group` | 2 subredes privades |
| **RDS Cluster** | `wordpress-db` | Aurora MySQL 3.x (MySQL 8.0) |
| **RDS Writer** | `wordpress-ha-aurora-writer` | `db.t3.medium` · us-east-1a |
| **RDS Reader** | `wordpress-db-reader` | `db.t3.medium` · us-east-1b |
| **EC2 Fase 1** | `web-server-fase1` | Nginx · subred pública · IP pública |
| **EC2 Fase 2** | `web-wordpress-1a` | WordPress · subred privada · sense IP pública |
| **Launch Template** | `lt-wordpress-ha` | AL2023 · t3.micro · ec2-sg · script WP |
| **ASG** | `asg-wordpress-ha` | 2 AZs privades · desired=2 · max=4 |
| **Target Group** | `tg-wordpress-http` | HTTP 80 · health `/wp-login.php` |
| **ALB** | `alb-wordpress-ha` | Internet-facing · 2 subredes públiques |

---

## 🔄 Flux de Tràfic

```
ACCÉS WEB:
Usuari → ALB (públic) → EC2 WordPress (privada) → RDS Aurora (privada)

INSTAL·LACIÓ DE PAQUETS (EC2 → Internet):
EC2 privada → NAT Gateway (públic) → Internet → dnf packages / WordPress

ADMINISTRACIÓ (tu → EC2):
Consola AWS → EC2 Instance Connect → EC2 (port 22)
```

---

## ⚠️ Errors Comuns i Solucions

### ❌ "Welcome to nginx!" en lloc de la pàgina personalitzada

**Causa**: El User Data ha escrit a `/var/www/html/` però Nginx serveix des de `/usr/share/nginx/html/`.

**Solució**: Connecta via **EC2 Instance Connect** i executa:
```bash
sudo cp /var/www/html/index.html /usr/share/nginx/html/index.html
sudo systemctl reload nginx
```

---

### ❌ "Error establishing a database connection"

**Causa A**: `ENDPOINT_RDS_AQUI` no s'ha substituit al User Data.

**Causa B**: La contrasenya del User Data no coincideix amb la de RDS.

**Causa C**: `rds-sg` no permet MySQL (3306) des de `ec2-sg`.

**Diagnosi**: Connecta via **EC2 Instance Connect**:
```bash
# Comprova el wp-config.php
grep -E "DB_HOST|DB_NAME|DB_USER" /var/www/html/wp-config.php

# Comprova la connexió a la BBDD
mysql -h ENDPOINT_RDS -u admin -p
# Quan et demani contrasenya: Sup3rins3gura!
```

---

### ❌ Health check "Unhealthy" al Target Group

**Causa A**: La EC2 encara no ha acabat d'iniciar (espera 5 minuts).

**Causa B**: WordPress no s'ha instal·lat via wizard (l'health check és `/wp-login.php`).

**Causa C**: Apache no ha arrencat.

**Diagnosi**: EC2 Instance Connect:
```bash
sudo systemctl status httpd
sudo tail -20 /var/log/httpd/error_log
```

---

### ❌ EC2 "Initial" al Target Group durant molt de temps (>10 min)

**Causa**: El NAT Gateway no funciona o la taula de rutes privada és incorrecta. La EC2 no pot descarregar WordPress.

**Diagnosi**: VPC → Route Tables → busca la RT privada → verifica que té `0.0.0.0/0 → nat-xxxxx`.

---

### ❌ Error creant RDS: "does not support db.t3.small"

**Causa**: Aurora MySQL 3.x (MySQL 8.0) no suporta `db.t3.small`.

**Solució**: Canvia a **`db.t3.medium`**. És la mida mínima suportada.

---

## 🔧 Accés a les EC2 — EC2 Instance Connect

EC2 Instance Connect permet obrir una terminal al navegador sense SSH ni claus. Funciona per a:
- EC2 **públiques** (Fase 1): directament
- EC2 **privades** (Fase 2+): cal tenir el port 22 al SG `ec2-sg` des de MyIP

**Com usar-lo:**
1. **EC2 Dashboard** → selecciona la instància
2. Clica **"Connect"** → pestanya **"EC2 Instance Connect"**
3. Clica **"Connect"** → s'obre terminal al navegador

> 🔒 Un cop acabis el debugging, elimina la regla SSH de `ec2-sg` per seguretat.

---

## 📋 Checklist de Captures de Pantalla

### FASE 1 — VPC i Nginx
- [ ] VPC creada — llista amb ✅ incloent NAT Gateway
- [ ] 4 SGs creats: alb-sg, ec2-sg, rds-sg, efs-sg
- [ ] EC2 `web-server-fase1` — **Running** + **2/2 checks passed**
- [ ] Navegador mostrant la pàgina blava "Nginx Funcionant" (NO "Welcome to nginx!")

### FASE 2 — WordPress + RDS
- [ ] DB Subnet Group `rds-private-subnet-group` creat amb 2 subredes privades
- [ ] RDS Aurora `wordpress-db` — estat **Available** — endpoint copiat
- [ ] EC2 `web-wordpress-1a` — subnet PRIVADA — Auto-assign public IP: **Disabled**
- [ ] Target Group `tg-wordpress-http` — EC2 en estat **Healthy**
- [ ] ALB `alb-wordpress-ha` — estat **Active**
- [ ] Navegador: wizard d'instal·lació de WordPress via DNS de l'ALB
- [ ] WordPress instal·lat — `/wp-admin` accessible

### FASE 5 — ASG + Alta Disponibilitat
- [ ] Launch Template `lt-wordpress-ha` creat (amb User Data amb endpoint RDS)
- [ ] ASG `asg-wordpress-ha` — Desired=2 — 2 AZs privades
- [ ] 2 EC2 noves del ASG en estat **Healthy** al Target Group
- [ ] Aurora Reader `wordpress-db-reader` — **Available** — us-east-1b
- [ ] Test resiliència: EC2 terminada → ASG crea nova → WordPress segueix OK

---

## 🚀 Siguents Passos (fora del laboratori)

1. **HTTPS amb ACM**: Certificat SSL gratuït d'AWS Certificate Manager → redirecció HTTP→HTTPS a l'ALB
2. **EFS**: Amazon Elastic File System per compartir `wp-content` (imatges, plugins) entre totes les EC2 de l'ASG
3. **CloudFront**: CDN global per servir contingut estàtic des del punt més proper a l'usuari
4. **CloudWatch**: Alarmes per CPU, errors HTTP 5xx, notificacions per email
5. **Terraform**: Automatitzar tot aquest desplegament amb Infrastructure as Code (ja ho tenim fet! 👆)

---

*Versió 4.0 — Juny 2026*
*Correccions: db.t3.medium (Aurora MySQL 8.x), dnf consistent, Aurora Reader a Fase 5, 3 instàncies al TG explicades, CIDRs reals del VPC Wizard, User Data clarificat.*
