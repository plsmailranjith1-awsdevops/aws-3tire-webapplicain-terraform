#!/bin/bash
set -eux
dnf install -y nodejs npm
mkdir -p /opt/app && cd /opt/app
cat > package.json <<'EOF'
${package}
EOF
cat > server.js <<'EOF'
${server}
EOF
npm install --omit=dev
cat > /etc/systemd/system/app.service <<EOF
[Unit]
After=network.target
[Service]
WorkingDirectory=/opt/app
ExecStart=/usr/bin/node server.js
Restart=always
Environment=PORT=3000
Environment=DB_HOST=${db_host}
Environment=DB_NAME=${db_name}
Environment=DB_USER=${db_user}
Environment=DB_PASSWORD=${db_password}
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now app
