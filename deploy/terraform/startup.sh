#!/usr/bin/env bash
# First-boot provisioning script for GCP Always-Free e2-micro (Debian 12)
set -euo pipefail

# 1. Configure 2 GB swap so Docker builds + Postgres + FastAPI run smoothly on 1 GB RAM
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# 2. Install Docker Engine, Docker Compose v2 plugin, and Git
if ! command -v docker >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y ca-certificates curl gnupg git
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
fi

# 3. Prepare application directory & placeholder landing page until Godot WebGL build is uploaded
mkdir -p /opt/ai-nations/client/builds/web
if [ ! -f /opt/ai-nations/client/builds/web/index.html ]; then
  cat <<'EOF' > /opt/ai-nations/client/builds/web/index.html
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>AI Nations 3D — Provisioned</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #080c18; color: #e2e8f0; padding: 3rem; max-width: 720px; margin: auto; }
    a { color: #38bdf8; }
    code { background: #1e293b; padding: 0.2rem 0.4rem; border-radius: 4px; }
  </style>
</head>
<body>
  <h1>AI Nations 3D Server is Live</h1>
  <p>FastAPI backend is proxied at <a href="/docs">/docs</a> and <a href="/api/world">/api/world</a>.</p>
  <p>Upload your exported Godot 4.8 WebGL build into <code>/opt/ai-nations/client/builds/web/</code> to launch the 3D browser client here.</p>
</body>
</html>
EOF
fi
