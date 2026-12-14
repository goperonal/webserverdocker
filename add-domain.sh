#!/bin/bash
set -e

# ==============================================================================
# Helper Script: Add New Domain & Issue Let's Encrypt SSL
# Usage:
#   Interactive : ./add-domain.sh
#   CLI Args    : ./add-domain.sh <domain> <type: php84|php83|proxy> <target> [email]
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITES_DIR="$SCRIPT_DIR/nginx/sites"

echo "========================================================"
echo " Nginx Domain Setup & Let's Encrypt SSL Helper"
echo "========================================================"

DOMAIN="$1"
TYPE="$2"
TARGET="$3"
EMAIL="$4"

# Interactive prompt if args not provided
if [ -z "$DOMAIN" ]; then
    read -rp "Enter domain name (e.g., app.example.com): " DOMAIN
fi

if [ -z "$TYPE" ]; then
    echo "Select application type:"
    echo "  1) PHP 8.4 (Laravel, modern PHP)"
    echo "  2) PHP 8.3 (WordPress, PHP 8.3 apps)"
    echo "  3) Reverse Proxy (Node.js, n8n, Python, Go, API)"
    read -rp "Choice [1-3]: " TYPE_NUM
    case "$TYPE_NUM" in
        1) TYPE="php84" ;;
        2) TYPE="php83" ;;
        3) TYPE="proxy" ;;
        *) echo "Invalid choice!"; exit 1 ;;
    esac
fi

if [ -z "$TARGET" ]; then
    if [ "$TYPE" = "proxy" ]; then
        read -rp "Enter upstream target (e.g., http://n8n:5678): " TARGET
    else
        read -rp "Enter document root inside container (e.g., /var/www/myproject/public): " TARGET
    fi
fi

if [ -z "$EMAIL" ]; then
    read -rp "Enter email for Let's Encrypt SSL notifications: " EMAIL
fi

CONF_FILE="$SITES_DIR/$DOMAIN.conf"

if [ -f "$CONF_FILE" ]; then
    read -rp "File $CONF_FILE already exists. Overwrite? (y/N): " CONFIRM
    if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
        echo "Aborted."
        exit 0
    fi
fi

echo ""
echo "[1/3] Issuing Let's Encrypt SSL certificate for $DOMAIN..."
docker exec certbot certbot certonly \
    --webroot \
    -w /var/certbot/www \
    -d "$DOMAIN" \
    --agree-tos \
    -m "$EMAIL" \
    --non-interactive || {
        echo "Failed to issue SSL certificate automatically."
        echo "Ensure the DNS A record for $DOMAIN points to this server's IP address."
        exit 1
    }

echo ""
echo "[2/3] Generating Nginx configuration at $CONF_FILE..."

if [ "$TYPE" = "proxy" ]; then
    cat << NGINX_CONF > "$CONF_FILE"
server {
    listen 80;
    server_name $DOMAIN;

    location /.well-known/acme-challenge/ {
        root /var/certbot/www;
    }

    location / {
        return 301 https://\$host\$request_uri;
    }
}

server {
    listen 443 ssl;
    http2 on;
    server_name $DOMAIN;

    ssl_certificate /etc/letsencrypt/live/$DOMAIN/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$DOMAIN/privkey.pem;
    include /etc/letsencrypt/options-ssl-nginx.conf;
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;

    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    client_max_body_size 64m;

    location / {
        resolver 127.0.0.11 valid=30s;
        set \$upstream "$TARGET";
        proxy_pass \$upstream;

        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;

        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$connection_upgrade;

        proxy_connect_timeout 60s;
        proxy_send_timeout 300s;
        proxy_read_timeout 300s;
    }
}
NGINX_CONF

else
    PHP_UPSTREAM="${TYPE}:9000"
    cat << NGINX_CONF > "$CONF_FILE"
server {
    listen 80;
    server_name $DOMAIN;

    location /.well-known/acme-challenge/ {
        root /var/certbot/www;
    }

    location / {
        return 301 https://\$host\$request_uri;
    }
}

server {
    listen 443 ssl;
    http2 on;
    server_name $DOMAIN;

    ssl_certificate /etc/letsencrypt/live/$DOMAIN/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$DOMAIN/privkey.pem;
    include /etc/letsencrypt/options-ssl-nginx.conf;
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;

    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    root $TARGET;
    index index.php index.html;

    client_max_body_size 64m;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ \.php$ {
        try_files \$uri =404;
        fastcgi_split_path_info ^(.+\.php)(/.+)$;
        fastcgi_pass $PHP_UPSTREAM;
        fastcgi_index index.php;
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        fastcgi_param PATH_INFO \$fastcgi_path_info;
        fastcgi_param HTTP_X_FORWARDED_PROTO https;
        fastcgi_param HTTP_X_FORWARDED_FOR \$proxy_add_x_forwarded_for;
        include fastcgi_params;

        fastcgi_connect_timeout 60s;
        fastcgi_send_timeout 300s;
        fastcgi_read_timeout 300s;
        fastcgi_buffer_size 32k;
        fastcgi_buffers 16 16k;
    }

    location ~* \.(jpg|jpeg|png|gif|svg|webp|ico|css|js|woff|woff2|ttf|eot)$ {
        expires 30d;
        add_header Cache-Control "public, no-transform, immutable";
        access_log off;
        log_not_found off;
        try_files \$uri =404;
    }

    location ~ /\.(?!well-known).* {
        deny all;
        access_log off;
        log_not_found off;
    }
}
NGINX_CONF
fi

echo "[3/3] Testing Nginx syntax and reloading..."
docker exec nginx nginx -t
docker exec nginx nginx -s reload

echo ""
echo "========================================================"
echo " Done! https://$DOMAIN is now active."
echo "========================================================"
