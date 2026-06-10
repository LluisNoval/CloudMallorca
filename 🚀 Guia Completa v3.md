# **🚀 Guia Completa v3.1**

## **Despliegue WordPress en AWS amb Alta Disponibilitat**

### **🔵 Estructura de la pràctica**

* **FASE 1**: Nginx en EC2 pública — verificar que sabem crear infraestructura bàsica  
* **FASE 2**: WordPress en EC2 privada \+ RDS Aurora (MySQL) — arquitectura real  
* **FASE 5**: Auto Scaling Group \+ Application Load Balancer — alta disponibilitat

**NOTA**: La numeració de fases segueix el pla docent global. Entre Fase 2 i Fase 5 hi ha altres pràctiques.

Prova crear key per connectar per si de cas.

---

## **📚 PART 1: Conceptes Bàsics**

### **1️⃣ EC2 — Servidor al núvol**

Una EC2 és un ordinador virtual dins d'AWS. Podem triar RAM, CPU, disc i sistema operatiu. En paguem per hora d'ús, i el Free Tier inclou 750h/mes de t2.micro o t3.micro.

### **2️⃣ VPC i Subredes**

| Component | Descripció Tècnica |
| ----- | ----- |
| **VPC** | Xarxa privada aïllada a AWS; defineix un bloc CIDR (ex: 10.0.0.0/16) |
| **Subred Pública** | Subred amb ruta a Internet Gateway; recursos amb IP pública (ALB, servidors web) |
| **Subred Privada** | Subred sense accés directe a Internet o via NAT; per EC2 prod, RDS, bases de dades |
| **Internet Gateway** | Connexió directa VPC ↔ Internet; associat a tota la VPC |
| **NAT Gateway** | Permet sortida d'EC2 privades a Internet sense acceptar connexions d'entrada |

### **3️⃣ Security Groups (SG)**

Un SG és un tallafoc virtual per instància. En aquesta pràctica creem 4 SGs:

| SG | Regles d'entrada |
| ----- | ----- |
| **alb-sg** | HTTP/HTTPS des de 0.0.0.0/0 — per al Load Balancer |
| **ec2-sg** | HTTP des de alb-sg; SSH des de MyIP — per a les EC2 |
| **rds-sg** | MySQL 3306 des de ec2-sg — per a la BBDD RDS |
| **efs-sg** | NFS 2049 des de ec2-sg — per a l'EFS (opcional Fase 2+) |

### **4️⃣ RDS — Base de dades gestionada**

Amazon RDS és una base de dades al núvol que AWS gestiona (backups, actualitzacions, failover). En aquesta pràctica usem Aurora MySQL perquè és compatible amb el script de WordPress i suporta Multi-AZ per a la Fase 5\.

### **5️⃣ ALB \+ ASG — Alta Disponibilitat (Fase 5\)**

* **Application Load Balancer (ALB)**: Distribueix tràfic entre múltiples EC2. Si una cau, l'ALB deixa d'enviar-li tràfic automàticament.  
* **Auto Scaling Group (ASG)**: Grup d'EC2 que s'escala automàticament. Usarem un Launch Template basat en la EC2 de la Fase 2\.

---

## **⚙️ FASE 1: Nginx en EC2 Pública**

**Objectiu**: Verificar que sabem crear infraestructura bàsica.

### **PAS 1: Crear la VPC (Wizard 'VPC and more')**

Anem a crear tota la xarxa en un sol pas amb l'assistent d'AWS.

#### **Pas 1.1: Accedir a VPC**

1. Barra de cerca superior → **VPC**  
2. Clica VPC → **VPC Dashboard**  
3. Clica **"Create VPC"**  
4. A dalt selecciona **"VPC and more"** (no "VPC only")

#### **Pas 1.2: Configurar la VPC**

| Camp | Valor |
| ----- | ----- |
| Name tag | vpc-lab-ha |
| IPv4 CIDR block | 10.0.0.0/16 |
| Number of AZs | 2 |
| Public subnets | 2 |
| Private subnets | 2 |
| NAT gateways | In 1 AZ (Regional) |
| VPC endpoints | None |

**⚠️ NAT Gateway és obligatori**

Les EC2 de la Fase 2 estan a subredes PRIVADES i necessiten `yum install` per baixar paquets. Sense NAT Gateway la instal·lació falla.

**Cost**: \~$0.045/hora. Per a labs curts (\~2h) el cost és inferior a $0.10.

5. Clica **"Create VPC"** i espera fins que tots els recursos tinguin ✅

#### **Pas 1.3: Habilitar auto-assign IP pública a subredes públiques**

6. VPC Dashboard → **Subnets**  
7. Selecciona `vpc-lab-ha-subnet-public1-us-east-1a`  
8. **Actions** → **Edit subnet settings** → ☑ **Enable auto-assign public IPv4 address** → Save  
9. Repeteix per a `vpc-lab-ha-subnet-public2-us-east-1b`

✅ **PAS 1 COMPLETAT — VPC creada amb 2 subredes públiques i 2 privades\!**

---

### **PAS 2: Crear els Security Groups**

Creem els 4 SGs de la pràctica ara, per tenir-los disponibles a cada fase. Aneu a **EC2 Dashboard** → **Security Groups** → **Create security group**.

#### **SG 1: alb-sg (per al Load Balancer)**

| Camp | Valor |
| ----- | ----- |
| Name | alb-sg |
| VPC | vpc-lab-ha |
| Inbound — HTTP | TCP 80 / Source: 0.0.0.0/0 |
| Inbound — HTTPS | TCP 443 / Source: 0.0.0.0/0 (opcional) |
| Outbound | All traffic (per defecte) |

#### **SG 2: ec2-sg (per a les instàncies EC2)**

| Camp | Valor |
| ----- | ----- |
| Name | ec2-sg |
| VPC | vpc-lab-ha |
| Inbound — HTTP | TCP 80 / Source: alb-sg ⭐ (SG com a source, no 0.0.0.0/0) |
| Inbound — SSH | TCP 22 / Source: My IP (per depurar) |
| Outbound | All traffic (per defecte) |

**⚠️ Inbound HTTP des de alb-sg, no des de 0.0.0.0/0**

A "Source" per al port 80, escriu `alb-sg` al camp i selecciona el SG. Això garanteix que NOMÉS el Load Balancer pot arribar a les EC2 (en Fase 1 ho saltem, en Fase 5 és crític).

Per a la Fase 1 pots posar 0.0.0.0/0 temporalment si la EC2 té IP pública, però actualitza-ho a la Fase 2\.

#### **SG 3: rds-sg (per a la base de dades RDS)**

| Camp | Valor |
| ----- | ----- |
| Name | rds-sg |
| VPC | vpc-lab-ha |
| Inbound — MySQL | TCP 3306 / Source: ec2-sg ⭐ |
| Outbound | All traffic (per defecte) |

#### **SG 4: efs-sg (per a EFS — Fase 2+)**

| Camp | Valor |
| ----- | ----- |
| Name | efs-sg |
| VPC | vpc-lab-ha |
| Inbound — NFS | TCP 2049 / Source: ec2-sg ⭐ |
| Outbound | All traffic (per defecte) |

✅ **PAS 2 COMPLETAT — 4 Security Groups creats\!**

---

### **PAS 3: Crear la primera EC2 amb Nginx (subxarxa pública)**

**Objectiu Fase 1**: EC2 pública, IP pública visible, Nginx servint una pàgina de prova.

#### **Pas 3.1: Configuració de la instància**

**EC2 Dashboard** → **Launch Instances**

| Camp | Valor |
| ----- | ----- |
| Name | web-server-1a |
| AMI | Amazon Linux 2023 |
| Instance type | t3.micro (Free Tier) |
| Key pair | vockey |
| VPC | vpc-lab-ha |
| Subnet | vpc-lab-ha-subnet-public1-us-east-1a ⭐ PÚBLICA |
| Auto-assign public IP | Enable ⭐ |
| Security Group | ec2-sg (Inbound: HTTP 0.0.0.0/0 \+ SSH My IP) |

**📝 Per a la Fase 1 el SG ec2-sg ha d'acceptar HTTP des de 0.0.0.0/0**

Edita temporalment ec2-sg: afegeix HTTP TCP 80 / 0.0.0.0/0 perquè puguis accedir a la EC2 directament per IP. A la Fase 2 ho traurem i només el ALB hi podrà arribar.

#### **Pas 3.2: User Data Script — Nginx ⭐ RUTA CORREGIDA v3**

**Advanced details** → **User data**. Atenció a la ruta `/usr/share/nginx/html/` (no `/var/www/html/`)

bash  
**\#\!/bin/bash**  
yum update \-y  
yum install \-y nginx  
systemctl enable nginx  
systemctl start nginx

\# ⭐ FIX v3: Amazon Linux 2023 usa /usr/share/nginx/html/ com a arrel web  
\# La v2 escrivia a /var/www/html/ i per aixo sempre sortia "Welcome to nginx\!"

cat \> /usr/share/nginx/html/index.html \<\< 'EOF'  
\<\!DOCTYPE html\>  
\<html\>  
\<head\>\<title\>Fase 1 \- Nginx OK\</title\>\</head\>  
\<body style="font-family:Arial; background:\#1a1a2e; color:white; text-align:center; padding:50px"\>  
 \<h1\>✅ Nginx Funcionant — Fase 1\</h1\>  
 \<p\>Hostname: $(hostname)\</p\>  
 \<p\>VPC: vpc-lab-ha | Subxarxa: PÚBLICA\</p\>  
\</body\>  
\</html\>  
EOF

10. Clica **"Launch instance"**

#### **Pas 3.3: Verificar**

11. EC2 Dashboard → **Instances** → `web-server-1a`  
12. Espera: **Instance state: Running** \+ **Status checks: 2/2 passed** (\~2-3 min)  
13. Copia la **Public IPv4 address**  
14. Obre: `http://xxx.xxx.xxx.xxx`

✅ **Hauries de veure la pàgina amb fons blau fosc i el text 'Nginx Funcionant'**

Si veus 'Welcome to nginx\!' la ruta del User Data és incorrecta. Connecta via **EC2 Instance Connect** i executa el bloc de codi del Pas 3.2 manualment.

✅ **FASE 1 COMPLETADA**

EC2 pública amb Nginx funcionant. Pots continuar amb la Fase 2\.

---

## **💾 FASE 2: WordPress \+ RDS Aurora**

**Objectiu**: WordPress en EC2 privada connectat a Aurora MySQL en RDS.

### **🔵 Arquitectura Fase 2**

Internet → ALB (subxarxa pública) → EC2 WordPress (subxarxa privada) → RDS Aurora (subxarxa privada)

La EC2 no tindrà IP pública. L'accés exterior SEMPRE passa pel Load Balancer.

---

### **PAS 4: Crear la RDS Aurora MySQL**

**Objectiu**: Crear la base de dades que usarà WordPress. La mateixa RDS s'aprofitarà a la Fase 5\.

#### **ℹ️ Per què Aurora MySQL i no MySQL estàndard?**

Aurora MySQL és fins a 5x més ràpid que MySQL estàndard. Suporta Multi-AZ natiu (1 writer \+ 1 reader en AZs diferents), que és el que configurarem a la Fase 5\. El preu al Free Tier és equivalent.

#### **NOVA INSTRUCCIÓ: Pas 4.0 — Crear DB Subnet Group (PRÈVIAMENT)**

**⚠️ IMPORTANT: Fes aquest pas ABANS de crear la RDS**

Aquesta és una nova instrucció necessària perquè AWS no permet crear subnet groups inline desde RDS.

##### **Pas 4.0.1: Accedir a RDS Subnet Groups**

1. Barra de cerca superior → **RDS**  
2. RDS Dashboard → Menú esquerre → **Subnet groups**  
3. Clica **"Create DB subnet group"**

##### **Pas 4.0.2: Configurar Subnet Group**

| Camp | Valor |
| ----- | ----- |
| **Name** | rds-private-subnet-group |
| **Description** | Subredes privades per WordPress RDS |
| **VPC** | vpc-lab-ha-vpc (vpc-0aa99e6a2b6f98d35) |

##### **Pas 4.0.3: Seleccionar Subredes PRIVADES**

En la secció **"Add subnets"**, selecciona **NOMÉS** aquestes dues:

| Availability Zone | Subred | CIDR |
| ----- | ----- | ----- |
| us-east-1a | vpc-lab-ha-subnet-private1-us-east-1a | 10.0.128.0/20 |
| us-east-1b | vpc-lab-ha-subnet-private2-us-east-1b | 10.0.144.0/20 |

**Verifica:**

* ✅ Només les 2 PRIVADES estan seleccionades  
* ❌ Les públiques NO estan seleccionades

##### **Pas 4.0.4: Crear Subnet Group**

Clica **"Create"**

✅ **PAS 4.0 COMPLETAT — DB Subnet Group creat amb subredes privades\!**

---

#### **Pas 4.1: Accedir a RDS**

15. Barra de cerca → **RDS** → **Create database**

#### **Pas 4.2: Configuració**

| Camp | Valor |
| ----- | ----- |
| **Engine** | Aurora (MySQL Compatible) |
| **Engine version** | Aurora MySQL 3.x (compatible MySQL 8.0) ⭐ (no la 2.x) |
| **Template** | Dev/Test |
| **DB cluster identifier** | wordpress-db |
| **Master username** | admin |
| **Master password** | Sup3rins3gura\! (guarda-ho\!) |
| **Instance class** | db.t3.small (Burstable) |
| **Multi-AZ** | Don't create Aurora Replica (ho activem a Fase 5\) |
| **VPC** | vpc-lab-ha |
| **DB Subnet Group** | rds-private-subnet-group ⭐ (la que creguem al Pas 4.0) |
| **Public access** | No ⭐ |
| **VPC Security Group** | rds-sg (elimina el default) |
| **Initial database name** | wordpressdb01 |
| **Backup retention** | 1 dia (suficient per al lab) |
| **Deletion protection** | OFF (per poder esborrar al final) |

**⚠️ Subnet Group de RDS ha d'usar subredes PRIVADES**

Assegura't que **"DB Subnet Group"** està establert a `rds-private-subnet-group` (la que vam crear al Pas 4.0). La base de dades MAI ha d'estar a una subxarxa pública.

16. Clica **"Create database"** i espera \~5-10 minuts fins que l'estat sigui **Available**

#### **Pas 4.3: Anotar l'endpoint**

17. **RDS** → **Databases** → `wordpress-db` → pestanya **Connectivity & security**  
18. Copia l'**Endpoint (Writer instance)**: té format `wordpress-db.cluster-xxxx.us-east-1.rds.amazonaws.com`  
19. Guarda aquest endpoint, el necessitaràs al Pas 5.3

✅ **PAS 4 COMPLETAT — RDS Aurora MySQL disponible\!**

---

### **PAS 5: Crear la EC2 WordPress (subxarxa privada)**

#### **Pas 5.1: Configuració de la instància**

| Camp | Valor |
| ----- | ----- |
| Name | web-wordpress-1a |
| AMI | Amazon Linux 2023 ⭐ (el script usa yum/dnf) |
| Instance type | t3.micro |
| Key pair | vockey |
| VPC | vpc-lab-ha |
| Subnet | vpc-lab-ha-subnet-private1-us-east-1a ⭐ PRIVADA |
| Auto-assign public IP | Disable ⭐ |
| Security Group | ec2-sg |

#### **Pas 5.2: User Data Script — WordPress All-in-One**

**IMPORTANT**: Substitueix `ENDPOINT_RDS_AQUI` per l'endpoint copiat al Pas 4.3 ABANS d'enganxar el script.

bash  
**\#\!/bin/bash**  
\# ═══════════════════════════════════════════════════════  
\# WordPress All-in-One — Amazon Linux 2023  
\# Substitueix ENDPOINT\_RDS\_AQUI per l'endpoint de la RDS  
\# ═══════════════════════════════════════════════════════

DB\_NAME\="wordpressdb01"  
DB\_USER\="admin"  
DB\_PASS\="Sup3rins3gura\!"  
DB\_HOST\="ENDPOINT\_RDS\_AQUI" \# \<-- canvia aixo\!

\# Actualitzar sistema  
dnf update \-y

\# Instal·lar Apache, PHP i extensions per WordPress  
dnf install \-y httpd php php-mysqlnd php-json php-gd php-mbstring \\  
 php-xml php-curl php-zip php-bcmath php-intl wget unzip

\# Habilitar i iniciar Apache  
systemctl enable httpd  
systemctl start httpd

\# Descarregar WordPress  
cd /var/www/html  
wget \-q https://wordpress.org/latest.tar.gz  
tar \-xzf latest.tar.gz \--strip-components=1  
rm latest.tar.gz  
chown \-R apache:apache /var/www/html

\# Configurar wp-config.php  
cp wp-config-sample.php wp-config.php  
sed \-i "s/database\_name\_here/${DB\_NAME}/" wp-config.php  
sed \-i "s/username\_here/${DB\_USER}/" wp-config.php  
sed \-i "s/password\_here/${DB\_PASS}/" wp-config.php  
sed \-i "s/localhost/${DB\_HOST}/" wp-config.php

\# Fix ALB: WordPress detecta correctament si ve d'HTTP darrere el balanceador  
sed \-i "/\\/\\\* That's all, stop editing/i \\  
if (isset(\\$\_SERVER\['HTTP\_X\_FORWARDED\_PROTO'\]) && \\  
 \\$\_SERVER\['HTTP\_X\_FORWARDED\_PROTO'\] \== 'https') {\\  
 \\$\_SERVER\['HTTPS'\] \= 'on';\\  
}\\  
define('WP\_HOME', 'http://' . \\$\_SERVER\['HTTP\_HOST'\]);\\  
define('WP\_SITEURL', 'http://' . \\$\_SERVER\['HTTP\_HOST'\]);" wp-config.php

chown apache:apache wp-config.php

\# .htaccess per a permalinks  
cat \> /var/www/html/.htaccess \<\< 'EOF'  
\# BEGIN WordPress  
\<IfModule mod\_rewrite.c\>  
RewriteEngine On  
RewriteBase /  
RewriteRule ^index\\.php$ \- \[L\]  
RewriteCond %{REQUEST\_FILENAME} \!-f  
RewriteCond %{REQUEST\_FILENAME} \!-d  
RewriteRule . /index.php \[L\]  
\</IfModule\>  
\# END WordPress  
EOF

\# Activar mod\_rewrite  
sed \-i 's/AllowOverride None/AllowOverride All/g' /etc/httpd/conf/httpd.conf  
systemctl restart httpd

**⚠️ Substitueix ENDPOINT\_RDS\_AQUI ABANS d'enganxar**

Si deixes `ENDPOINT_RDS_AQUI` sense canviar, WordPress no podrà connectar-se a la BBDD i veuràs un error en accedir al web.

20. Clica **"Launch instance"**

#### **Pas 5.3: Crear un ALB temporal per accedir a la EC2 privada**

Com la EC2 no té IP pública, necessitem un Application Load Balancer per accedir-hi. Aquest mateix ALB s'usarà a la Fase 5\.

**Crea un Target Group primer:**

| Camp | Valor |
| ----- | ----- |
| Type | Instances |
| Name | tg-wordpress-http |
| Protocol / Port | HTTP / 80 |
| VPC | vpc-lab-ha |
| Health check path | /wp-login.php |
| Targets | web-wordpress-1a (registra-la al port 80\) |

**Crea l'ALB:**

| Camp | Valor |
| ----- | ----- |
| Name | alb-wordpress-ha |
| Scheme | Internet-facing |
| VPC | vpc-lab-ha |
| Subnets | subnet-public1-us-east-1a \+ subnet-public2-us-east-1b ⭐ PÚBLIQUES |
| Security Group | alb-sg |
| Listener | HTTP:80 Forward to tg-wordpress-http |

Espera \~2 min fins que l'ALB estigui **Active** i les EC2 al Target Group siguin **Healthy**.

#### **Pas 5.4: Completar la instal·lació de WordPress**

21. Obre el navegador amb el DNS del ALB: `http://alb-wordpress-ha-xxxx.us-east-1.elb.amazonaws.com`  
22. Hauries de veure el wizard d'instal·lació de WordPress  
23. Omple: idioma, nom del lloc, usuari admin, contrasenya, email → **"Install WordPress"**  
24. Inicia sessió al panell d'administració: `/wp-admin`

✅ **FASE 2 COMPLETADA**

WordPress instal·lat i accessible via ALB. La RDS Aurora emmagatzema les dades.

Guarda el DNS de l'ALB: el reusaràs a la Fase 5\.

---

## **🔄 FASE 5: Auto Scaling Group \+ Load Balancer (Alta Disponibilitat)**

**Objectiu**: Escalar automàticament la capa web. La RDS de la Fase 2 és compartida.

### **🔵 Arquitectura Fase 5 — Alta Disponibilitat completa**

Internet → ALB (2 AZs públiques) → ASG EC2 WordPress (2 AZs privades) → RDS Aurora (Multi-AZ)

El ASG crea noves EC2 quan la càrrega augmenta i les elimina quan baixa. El ALB distribueix el tràfic entre totes les EC2 del grup.

---

### **PAS 6: Crear el Launch Template**

Un Launch Template és la "recepta" que el ASG usarà per crear noves EC2 automàticament. Ha de contenir la mateixa configuració que la EC2 de la Fase 2 (inclòs el User Data).

25. **EC2 Dashboard** → **Launch Templates** → **"Create launch template"**

| Camp | Valor |
| ----- | ----- |
| Template name | lt-wordpress-ha |
| AMI | Amazon Linux 2023 (mateixa que Fase 2\) |
| Instance type | t3.micro |
| Key pair | vockey |
| Security Group | ec2-sg |
| User Data | El mateix script del Pas 5.2 ⭐ (amb endpoint RDS ja configurat) |

**⚠️ El User Data del Launch Template ha de tenir l'endpoint RDS ja substituit**

Copia el script del Pas 5.2 amb `DB_HOST` ja configurat. Si el deixes com `ENDPOINT_RDS_AQUI`, cada nova EC2 del ASG fallarà en connectar a la BBDD.

26. Clica **"Create launch template"**

✅ **PAS 6 COMPLETAT — Launch Template creat\!**

---

### **PAS 7: Crear el Auto Scaling Group**

27. **EC2 Dashboard** → **Auto Scaling Groups** → **"Create Auto Scaling group"**

#### **Pas 7.1: Configuració bàsica**

| Camp | Valor |
| ----- | ----- |
| Name | asg-wordpress-ha |
| Launch template | lt-wordpress-ha |
| VPC | vpc-lab-ha |
| Subnets | subnet-priv-1a \+ subnet-priv-1b ⭐ PRIVADES (2 AZs) |

#### **Pas 7.2: Integrar amb el Load Balancer existent**

| Camp | Valor |
| ----- | ----- |
| Load balancing | Attach to an existing load balancer |
| Target group | tg-wordpress-http (el creat a la Fase 2\) |
| Health check type | ELB (l'ALB comprova si les EC2 responen) |
| Health check grace period | 300 seconds (deixa temps a WordPress d'iniciar) |

#### **Pas 7.3: Mida del grup**

| Camp | Valor |
| ----- | ----- |
| Desired capacity | 2 (sempre 2 EC2 en execució) |
| Minimum capacity | 1 |
| Maximum capacity | 4 |
| Scaling policies | Target tracking — CPU \> 70% afegeix instàncies |

28. Revisa el resum i clica **"Create Auto Scaling group"**

#### **Pas 7.4: Verificar que el ASG crea les EC2**

29. **Auto Scaling Groups** → `asg-wordpress-ha` → pestanya **Activity**  
30. Hauries de veure 2 entrades "Launching a new EC2 instance"  
31. **EC2 Dashboard** → **Instances**: apareixeran `web-wordpress-1a` i `web-wordpress-1b` (noves, creades pel ASG)  
32. **Target Groups** → `tg-wordpress-http` → **Targets**: espera que les 2 noves EC2 passin a **Healthy**

✅ **PAS 7 COMPLETAT — ASG creat amb 2 EC2 en 2 AZs\!**

---

### **PAS 8: Test Final d'Alta Disponibilitat**

#### **Pas 8.1: Accedir via ALB**

33. Obre el navegador: `http://alb-wordpress-ha-xxxx.us-east-1.elb.amazonaws.com`  
34. Hauries de veure la pàgina de WordPress funcionant normalment

#### **Pas 8.2: Provar la resiliència**

35. **EC2 Dashboard** → **Instances** → selecciona una de les EC2 del ASG  
36. **Actions** → **Instance State** → **Terminate**  
37. Actualitza el navegador — WordPress segueix funcionant (l'ALB redirigeix a l'altra EC2)  
38. Espera \~2 min: el ASG detecta que té menys de 2 EC2 i en crea una de nova automàticament

✅ **FASE 5 COMPLETADA — Alta Disponibilitat funcionant\!**

2 EC2 en 2 AZs. Si una cau, l'altra continua servint. El ASG la reposa automàticament.

---

## **🏆 Resum de l'Arquitectura Final**

| Component | Detall |
| ----- | ----- |
| **VPC** | vpc-lab-ha — 10.0.0.0/16 — 2 AZs |
| **Subredes públiques** | subnet-pub-1a (10.0.0.0/24) \+ subnet-pub-1b (10.0.1.0/24) |
| **Subredes privades** | subnet-priv-1a (10.0.2.0/24) \+ subnet-priv-1b (10.0.3.0/24) |
| **NAT Gateway** | nat-lab-ha (subred pública 1a) |
| **SG ALB** | alb-sg: HTTP/HTTPS des d'Internet |
| **SG EC2** | ec2-sg: HTTP des de alb-sg; SSH des de MyIP |
| **SG RDS** | rds-sg: MySQL 3306 des de ec2-sg |
| **SG EFS** | efs-sg: NFS 2049 des de ec2-sg |
| **RDS** | wordpress-db: Aurora MySQL, subredes privades, rds-sg |
| **DB Subnet Group** | rds-private-subnet-group: subredes privades 1a \+ 1b |
| **Launch Template** | lt-wordpress-ha: AL2023, t3.micro, ec2-sg, script WP |
| **Auto Scaling Group** | asg-wordpress-ha: 2 AZs privades, desired=2, max=4 |
| **ALB** | alb-wordpress-ha: Internet-facing, subredes públiques, alb-sg |
| **Target Group** | tg-wordpress-http: HTTP 80, health /wp-login.php |

---

## **🔄 Flux de Tràfic**

**Flux públic:**

Internet → ALB (pública) → EC2 WordPress (privada) → RDS Aurora (privada)

**Flux de sortida (actualitzacions EC2):**

EC2 privada → NAT Gateway (pública) → Internet → dnf/yum packages

**Flux de manteniment:**

Tu (consola AWS) → EC2 Instance Connect → EC2 privada (port 22 temporal)  
---

## **⚠️ Errors Comuns i Solucions**

### **❌ La pàgina mostra 'Welcome to nginx\!' (no el contingut personalitzat)**

**Causa**: Ruta incorrecta al User Data

El script ha escrit a `/var/www/html/index.html` però Nginx a Amazon Linux 2023 serveix des de `/usr/share/nginx/html/`

**Solució**: Connecta via **EC2 Instance Connect** i executa:

bash  
\# Connecta via EC2 Instance Connect (EC2 → Connect → EC2 Instance Connect)  
sudo cp /var/www/html/index.html /usr/share/nginx/html/index.html

\# O escriu directament:  
sudo bash \-c 'cat \> /usr/share/nginx/html/index.html \<\< EOF  
\<body style="background:\#1a1a2e;color:white;text-align:center;padding:50px"\>  
 \<h1\>Nginx OK\</h1\>  
\</body\>  
EOF'

sudo systemctl reload nginx  
---

### **❌ WordPress no carrega — Error de connexió a la BBDD**

**Causa 1**: El `DB_HOST` del script té `ENDPOINT_RDS_AQUI` sense substituir

**Causa 2**: El SG `rds-sg` no permet MySQL (3306) des de `ec2-sg`

**Solució**: Connecta via **EC2 Instance Connect**:

bash  
\# Comprova la connexió a la BBDD:  
mysql \-h ENDPOINT\_RDS \-u admin \-p wordpressdb01

\# Si falla: comprova rds-sg → Inbound → TCP 3306 des de ec2-sg  
\# Si l'endpoint és incorrecte, edita wp-config.php:  
sudo nano /var/www/html/wp-config.php  
\# Busca DB\_HOST i actualitza-ho  
---

### **❌ Health check Unhealthy al Target Group**

**Causa 1**: La EC2 encara no ha acabat d'iniciar (espera 3-5 min)

**Causa 2**: Apache/Nginx no ha arrencat — revisa el log del User Data

**Causa 3**: El health check path és `/wp-login.php` però WordPress no s'ha instal·lat

**Solució**: **EC2 Instance Connect** → `sudo systemctl status httpd` o `sudo systemctl status nginx`

---

### **❌ EC2 en 'Initial' al Target Group durant molt de temps**

**Causa**: NAT Gateway no configurat o ruta privada incorrecta

**Diagnosi**: **VPC** → **Route Tables** → busca la RT privada → comprova que té `0.0.0.0/0` → `nat-xxxxx`

---

## **🔧 Com depurar: EC2 Instance Connect**

**📝 El Learner Lab no permet IAM Roles personalitzats — usa EC2 Instance Connect**

EC2 Instance Connect permet obrir una terminal al navegador sense necesitar SSH ni IAM Role. Funciona en EC2 de subredes públiques. Per a EC2 privades cal afegir temporalment SSH (port 22\) al SG `ec2-sg` des de MyIP.

39. **EC2 Dashboard** → selecciona la instància  
40. Clica **"Connect"** → pestanya **"EC2 Instance Connect"**  
41. Clica **"Connect"** → s'obre terminal al navegador  
42. Un cop acabes el debugging, elimina la regla SSH de `ec2-sg` per seguretat

---

## **📋 Checklist de Captures**

### **FASE 1 — VPC i Nginx**

* ☐ VPC creada — llista ✅ incloent 'Create NAT gateway'  
* ☐ 4 SGs creats: alb-sg, ec2-sg, rds-sg, efs-sg  
* ☐ EC2 web-server-1a en estat **Running** \+ **2/2 checks**  
* ☐ Navegador mostrant la pàgina blava (no 'Welcome to nginx\!')

### **FASE 2 — WordPress \+ RDS**

* ☐ **DB Subnet Group** `rds-private-subnet-group` creat ✅  
* ☐ RDS Aurora en estat **Available** — endpoint copiat  
* ☐ EC2 web-wordpress-1a en subnet PRIVADA (**Auto-assign: Disable**)  
* ☐ Target Group tg-wordpress-http — EC2 en **Healthy**  
* ☐ ALB alb-wordpress-ha en estat **Active**  
* ☐ Navegador: wizard d'instal·lació de WordPress via DNS ALB  
* ☐ WordPress instal·lat — accés a `/wp-admin` funcionant

### **FASE 5 — ASG \+ HA**

* ☐ Launch Template lt-wordpress-ha creat  
* ☐ ASG asg-wordpress-ha amb **Desired=2** en 2 AZs privades  
* ☐ 2 EC2 noves creades pel ASG en estat **Healthy** al TG  
* ☐ WordPress accessible via ALB amb 2 EC2 actives  
* ☐ Test resiliència: EC2 terminada → ASG crea nova → WordPress segueix OK

---

## **🚀 Siguents Passos (fora del laboratori)**

43. **RDS Multi-AZ**: Activa el reader node a una 2a AZ per a failover automàtic  
44. **ACM \+ HTTPS**: Certificat SSL gratuït d'AWS Certificate Manager \+ redirecció HTTP→HTTPS a l'ALB  
45. **EFS**: Amazon Elastic File System per compartir el directori wp-content entre totes les EC2 del ASG  
46. **CloudFront**: CDN global per servir imatges i CSS des del edge més proper a l'usuari  
47. **CloudWatch \+ Alarmes**: Monitorització de CPU, errors HTTP 5xx i notificacions per email  
48. **Terraform**: Automatitzar tot el desplegament amb Infrastructure as Code

---

**Versió 3.1 — Juny 2026 | Correccions: Pas 4.0 DB Subnet Group integrat, ruta Nginx, Fase 2 WordPress+RDS, Fase 5 ASG+ALB**

—  
Canvis treure accents a les configs, donen errors.