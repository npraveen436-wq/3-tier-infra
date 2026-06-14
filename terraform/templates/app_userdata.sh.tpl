#!/bin/bash
set -xe
exec > /var/log/user-data.log 2>&1

dnf update -y
dnf install -y git mariadb105 gcc-c++ make tar

# --- Node.js 16 via nvm (matches the app) ---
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
npm install -g pm2
ln -sf "$NODE_BIN/pm2" /usr/local/bin/pm2

# --- Fetch application code ---
git clone ${repo_url} /tmp/src || true
APP_SRC="$(find /tmp/src -type d -name app-tier | head -1)"
mkdir -p /home/ec2-user/app-tier
cp -r "$APP_SRC"/. /home/ec2-user/app-tier/
cd /home/ec2-user/app-tier

# --- DB connection config (overwrites repo default) ---
cat > DbConfig.js <<'CFG'
module.exports = Object.freeze({
    DB_HOST : '${db_host}',
    DB_USER : '${db_user}',
    DB_PWD : '${db_pass}',
    DB_DATABASE : '${db_name}'
});
CFG

# --- Create table (database '${db_name}' is auto-created by RDS) ---
for i in $(seq 1 30); do
  if mysqladmin ping -h ${db_host} -u ${db_user} -p'${db_pass}' --silent; then break; fi
  echo "waiting for RDS... ($i)"; sleep 10
done

mysql -h ${db_host} -u ${db_user} -p'${db_pass}' ${db_name} <<'SQL'
CREATE TABLE IF NOT EXISTS transactions(
  id INT NOT NULL AUTO_INCREMENT,
  amount DECIMAL(10,2),
  description VARCHAR(100),
  PRIMARY KEY(id)
);
SQL

# --- Start the app with pm2 ---
npm install
npm install mysql2
pm2 start index.js --name app-tier
env PATH=$PATH:/usr/local/bin pm2 startup systemd -u root --hp /root
pm2 save
