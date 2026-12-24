#!/usr/bin/env bash
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
sudo cp "${REPO_DIR}/nginx/sites-available/"* /etc/nginx/sites-available/
sudo cp "${REPO_DIR}/nginx/conf.d/"*.conf /etc/nginx/conf.d/
sudo nginx -t
sudo systemctl reload nginx
echo "✔ Nginx configs synced and reloaded."
