#!/bin/bash
set -xe
exec > /var/log/user-data.log 2>&1

dnf update -y
dnf install -y git nginx tar

# --- Node.js 16 via nvm ---
export NVM_DIR=/root/.nvm
mkdir -p "$NVM_DIR"
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash
. "$NVM_DIR/nvm.sh"
nvm install 16
nvm use 16
NODE_BIN="$(dirname "$(nvm which 16)")"
ln -sf "$NODE_BIN/node" /usr/local/bin/node
ln -sf "$NODE_BIN/npm"  /usr/local/bin/npm
ln -sf "$NODE_BIN/npx"  /usr/local/bin/npx

# --- Fetch + build the React web tier ---
git clone ${repo_url} /tmp/src || true
WEB_SRC="$(find /tmp/src -type d -name web-tier | head -1)"
mkdir -p /home/ec2-user/web-tier
cp -r "$WEB_SRC"/. /home/ec2-user/web-tier/
cd /home/ec2-user/web-tier
npm install
npm run build

# --- nginx: serve the build, proxy /api/ to the internal ALB ---
cat > /etc/nginx/nginx.conf <<'NGINX'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log;
pid /run/nginx.pid;
events { worker_connections 1024; }
http {
  include       /etc/nginx/mime.types;
  default_type  application/octet-stream;
  sendfile      on;
  keepalive_timeout 65;

  server {
    listen 80;
    server_name _;

    root  /home/ec2-user/web-tier/build;
    index index.html;

    location / {
      try_files $uri /index.html;
    }

    location /api/ {
      proxy_pass http://${internal_alb_dns}:80/;
    }
  }
}
NGINX

chmod -R 755 /home/ec2-user
systemctl enable nginx
systemctl restart nginx
