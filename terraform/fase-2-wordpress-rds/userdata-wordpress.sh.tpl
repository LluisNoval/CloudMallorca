#!/bin/bash
set -e

# ─── Variables injectades per Terraform ───────────────────────
DB_HOST="${db_host}"
DB_NAME="${db_name}"
DB_USER="${db_user}"
DB_PASS="${db_password}"
ALB_DNS="${alb_dns}"
WP_DIR="/var/www/html"

# ─── Actualitzar sistema ────────────────────────────────────
dnf update -y

# ─── Instal·lar Apache, PHP 8.2 i extensions necessàries ────
dnf install -y httpd wget php php-mysqlnd php-fpm php-json \
  php-mbstring php-xml php-gd php-zip php-curl php-opcache \
  mariadb105 # client MySQL per verificar connexió

# ─── Configurar PHP-FPM ─────────────────────────────────────
sed -i 's/;cgi.fix_pathinfo=1/cgi.fix_pathinfo=0/' /etc/php.ini

# ─── Habilitar i iniciar serveis ────────────────────────────
systemctl enable httpd php-fpm
systemctl start httpd php-fpm

# ─── Descarregar i instal·lar WordPress ─────────────────────
cd /tmp
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
cp -r wordpress/* "$WP_DIR/"

# ─── Permisos correctes per a Apache ─────────────────────────
chown -R apache:apache "$WP_DIR"
find "$WP_DIR" -type d -exec chmod 755 {} \;
find "$WP_DIR" -type f -exec chmod 644 {} \;

# ─── Crear wp-config.php ─────────────────────────────────────
cp "$WP_DIR/wp-config-sample.php" "$WP_DIR/wp-config.php"

sed -i "s/database_name_here/$DB_NAME/"   "$WP_DIR/wp-config.php"
sed -i "s/username_here/$DB_USER/"        "$WP_DIR/wp-config.php"
sed -i "s/password_here/$DB_PASS/"        "$WP_DIR/wp-config.php"
sed -i "s/localhost/$DB_HOST/"            "$WP_DIR/wp-config.php"

# ─── Claus de seguretat úniques (genera noves) ───────────────
SALT=$(curl -s https://api.wordpress.org/secret-key/1.1/salt/)
# Eliminar les línies de claus existents i afegir-les noves
python3 -c "
import re, sys

with open('$WP_DIR/wp-config.php', 'r') as f:
    content = f.read()

# Eliminar bloc de claus existent
content = re.sub(
    r\"define\('AUTH_KEY'.*?define\('NONCE_SALT'.*?\);\n\",
    '',
    content,
    flags=re.DOTALL
)

# Inserir noves claus
salt = '''$SALT'''
content = content.replace(\"/**#@-*/\", salt + \"\n/**#@-*/\")

with open('$WP_DIR/wp-config.php', 'w') as f:
    f.write(content)
"

# ─── Configuració extra per Learner Lab (URL via ALB) ────────
cat >> "$WP_DIR/wp-config.php" <<'WPCONFIG'

/* URL del site via ALB */
define('WP_HOME',    'http://' . $_SERVER['HTTP_HOST']);
define('WP_SITEURL', 'http://' . $_SERVER['HTTP_HOST']);

/* Millorar rendiment */
define('WP_MEMORY_LIMIT', '256M');

/* Desactivar editor de fitxers (seguretat) */
define('DISALLOW_FILE_EDIT', true);
WPCONFIG

# ─── Configurar VirtualHost d'Apache ──────────────────────────
cat > /etc/httpd/conf.d/wordpress.conf <<'APACHE'
<VirtualHost *:80>
    DocumentRoot /var/www/html
    DirectoryIndex index.php index.html

    <Directory /var/www/html>
        Options FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    # Headers per proxy (ALB)
    RequestHeader set X-Forwarded-Proto "http"
</VirtualHost>
APACHE

# ─── .htaccess per permalinks ──────────────────────────────────
cat > "$WP_DIR/.htaccess" <<'HTACCESS'
# BEGIN WordPress
<IfModule mod_rewrite.c>
RewriteEngine On
RewriteBase /
RewriteRule ^index\.php$ - [L]
RewriteCond %%{REQUEST_FILENAME} !-f
RewriteCond %%{REQUEST_FILENAME} !-d
RewriteRule . /index.php [L]
</IfModule>
# END WordPress
HTACCESS

chown apache:apache "$WP_DIR/.htaccess"

# ─── Habilitar mod_rewrite ─────────────────────────────────────
sed -i 's/#LoadModule rewrite_module/LoadModule rewrite_module/' \
  /etc/httpd/conf.modules.d/00-base.conf 2>/dev/null || true

# ─── Reiniciar Apache ─────────────────────────────────────────
systemctl restart httpd

# ─── Esperar que la BD estigui disponible (fins 5 min) ────────
echo "Esperant que RDS estigui disponible..."
for i in $(seq 1 30); do
  if mysql -h "$DB_HOST" -u "$DB_USER" -p"$DB_PASS" -e "SELECT 1;" 2>/dev/null; then
    echo "Connexió a RDS OK"
    break
  fi
  echo "Intent $i/30 – esperant 10s..."
  sleep 10
done

echo "User Data de WordPress completat!"
