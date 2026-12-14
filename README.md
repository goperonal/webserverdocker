# Docker Web Server Stack

A production-ready Docker Compose web hosting and reverse-proxy stack featuring **Nginx**, **Certbot (Let's Encrypt SSL)**, **PHP 8.3 & 8.4 (FPM)**, **MySQL 8.0**, and **n8n**.

---

## Architecture

- **Nginx (`nginx:alpine`)**: Edge reverse proxy and web server handling HTTP/2, TLS termination (ports 80 & 443), WebSocket upgrades, rate limiting, and FastCGI/proxy caching.
- **Certbot (`certbot/certbot`)**: Automated Let's Encrypt certificate issuance and renewal via webroot ACME challenge.
- **PHP 8.3 & 8.4 FPM**: Custom Alpine-based PHP-FPM images with Composer, Redis, GD (WebP/JPEG/FreeType), OPcache, and WP-CLI (on 8.3).
- **MySQL 8.0**: Relational database bound to `127.0.0.1` by default.
- **n8n**: Workflow automation service bound to `127.0.0.1` behind Nginx.

---

## Directory Structure

```text
.
├── .env.example                 # Environment variables template (copy to .env)
├── .gitignore                   # Excludes live configs, secrets, SSL certs, and DB data
├── LICENSE                      # MIT License
├── README.md                    # Documentation
├── add-domain.sh                # Interactive helper to issue SSL & generate Nginx vhosts
├── docker-compose.yml           # Service definitions
├── mysql/
│   └── conf.d/
│       └── performance.cnf.example
├── nginx/
│   ├── nginx.conf               # Main Nginx configuration
│   ├── conf.d/                  # Modular configs (*.example templates included)
│   └── sites/                   # Virtual hosts (*.example templates included)
├── php/
│   ├── 8.3/                     # PHP 8.3-FPM Dockerfile, php.ini, pool.conf
│   └── 8.4/                     # PHP 8.4-FPM Dockerfile, php.ini, pool.conf
└── scripts/
    └── health-check.sh.example  # Sample health-check script
```

---

## Quick Start

### 1. Configure Environment Variables
```bash
cp .env.example .env
# Edit .env and set strong passwords and N8N_ENCRYPTION_KEY
```

### 2. Prepare Configuration Files from Templates
Copy the `*.example` templates you need and strip the `.example` suffix:
```bash
# Nginx modular configs (required: 01-websocket.conf, default.conf)
for f in nginx/conf.d/*.example; do
  cp "$f" "${f%.example}"
done

# Optional: MySQL tuning config
cp mysql/conf.d/performance.cnf.example mysql/conf.d/performance.cnf

# Optional: Starter Nginx virtual host
cp nginx/sites/example-reverse-proxy.conf.example nginx/sites/app.example.com.conf
```

### 3. Create External Docker Resources
```bash
docker network create app-network
docker volume create docker_n8n_data
```

### 4. Start the Stack
```bash
docker compose up -d --build
```

---

## Adding a New Domain with Let's Encrypt SSL

Ensure your domain's DNS `A` record points to your server, then run:
```bash
./add-domain.sh
```
Or pass arguments directly:
```bash
./add-domain.sh app.example.com proxy http://my-service:3000 admin@example.com
./add-domain.sh blog.example.com php84 /var/www/blog/public admin@example.com
```

---

## Common Operations

- **Test Nginx configuration:**
  ```bash
  docker exec nginx nginx -t
  ```
- **Zero-downtime Nginx reload:**
  ```bash
  docker exec nginx nginx -s reload
  ```
- **View container logs:**
  ```bash
  docker compose logs -f nginx
  ```

---

## Security Notes

- Never commit `.env`, live `nginx/sites/*.conf`, `nginx/conf.d/*.conf`, SSL certificates, or database dumps. All of these are excluded by `.gitignore`.
- Generate a strong random value for `N8N_ENCRYPTION_KEY` (e.g., `openssl rand -hex 32`) before starting `n8n`.

---

## License

This project is licensed under the [MIT License](LICENSE).
