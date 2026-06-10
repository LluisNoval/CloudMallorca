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

# ─── Instal·lar Apache, PHP 8.2, MySQL client ───────────────
dnf install -y httpd wget php php-mysqlnd php-fpm php-json \
  php-mbstring php-xml php-gd php-zip php-curl php-opcache \
  mariadb105

# ─── Configurar PHP ─────────────────────────────────────────
sed -i 's/;cgi.fix_pathinfo=1/cgi.fix_pathinfo=0/' /etc/php.ini

# ─── Habilitar serveis ───────────────────────────────────────
systemctl enable httpd php-fpm
systemctl start httpd php-fpm

# ─── Descarregar WordPress ───────────────────────────────────
cd /tmp
wget -q https://wordpress.org/latest.tar.gz
tar -xzf latest.tar.gz
cp -r wordpress/* "$WP_DIR/"

# ─── Permisos ────────────────────────────────────────────────
chown -R apache:apache "$WP_DIR"
find "$WP_DIR" -type d -exec chmod 755 {} \;
find "$WP_DIR" -type f -exec chmod 644 {} \;

# ─── wp-config.php ───────────────────────────────────────────
cp "$WP_DIR/wp-config-sample.php" "$WP_DIR/wp-config.php"

sed -i "s/database_name_here/$DB_NAME/"   "$WP_DIR/wp-config.php"
sed -i "s/username_here/$DB_USER/"        "$WP_DIR/wp-config.php"
sed -i "s/password_here/$DB_PASS/"        "$WP_DIR/wp-config.php"
sed -i "s/localhost/$DB_HOST/"            "$WP_DIR/wp-config.php"

# ─── Claus de seguretat ──────────────────────────────────────
SALT=$(curl -s https://api.wordpress.org/secret-key/1.1/salt/ || echo "")
if [ -n "$SALT" ]; then
  # Inserir claus de seguretat al fitxer
  python3 -c "
import re
with open('$WP_DIR/wp-config.php', 'r') as f:
    content = f.read()
content = re.sub(
    r\"define\('AUTH_KEY'.*?define\('NONCE_SALT'.*?\);\",
    '''$SALT''',
    content,
    flags=re.DOTALL
)
with open('$WP_DIR/wp-config.php', 'w') as f:
    f.write(content)
"
fi

# ─── Configuració dinàmica (URL via ALB) ────────────────────
cat >> "$WP_DIR/wp-config.php" <<'WPCONFIG'

/* URL dinàmica via ALB/CloudFront */
if (isset($_SERVER['HTTP_HOST'])) {
    define('WP_HOME',    'http://' . $_SERVER['HTTP_HOST']);
    define('WP_SITEURL', 'http://' . $_SERVER['HTTP_HOST']);
}

/* Memòria i rendiment */
define('WP_MEMORY_LIMIT',     '256M');
define('WP_MAX_MEMORY_LIMIT', '512M');

/* Seguretat */
define('DISALLOW_FILE_EDIT', true);

/* Compatibilitat ALB (proxy invers) */
if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) && $_SERVER['HTTP_X_FORWARDED_PROTO'] === 'https') {
    $_SERVER['HTTPS'] = 'on';
}
WPCONFIG

# ─── VirtualHost Apache ──────────────────────────────────────
cat > /etc/httpd/conf.d/wordpress.conf <<'APACHE'
<VirtualHost *:80>
    DocumentRoot /var/www/html
    DirectoryIndex index.php index.html

    <Directory /var/www/html>
        Options FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    RequestHeader set X-Forwarded-Proto "http"

    # Logs d'accés per debugging
    ErrorLog  /var/log/httpd/wordpress-error.log
    CustomLog /var/log/httpd/wordpress-access.log combined
</VirtualHost>
APACHE

# ─── .htaccess per permalinks ────────────────────────────────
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

# ─── Reiniciar Apache ────────────────────────────────────────
systemctl restart httpd

# ─── Health check endpoint per a l'ALB ──────────────────────
# Si /wp-login.php no existeix, crea un endpoint simple
if [ ! -f "$WP_DIR/wp-login.php" ]; then
  echo "<?php http_response_code(200); echo 'OK'; ?>" \
    > "$WP_DIR/healthcheck.php"
fi

echo "User Data de WordPress (ASG) completat a $(date)"
