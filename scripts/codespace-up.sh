#!/usr/bin/env bash
# GitHub Codespaces: start the HPMS stack from the Docker Hub images in deploy/versions.env.
# Run by .devcontainer/devcontainer.json on every codespace start; safe to re-run by hand.
set -euo pipefail
cd "$(dirname "$0")/.."

# First start: a .env with fresh random secrets (hex, because they go into database URLs).
if [ ! -f .env ]; then
  cp .env.example .env
  for v in API_KEY POSTGRES_PASSWORD GUEST_DB_PASSWORD ROOM_DB_PASSWORD \
           RESERVATION_DB_PASSWORD CLEANING_DB_PASSWORD RABBITMQ_PASSWORD GRAFANA_ADMIN_PASSWORD; do
    sed -i "s/^$v=.*/$v=$(openssl rand -hex 16)/" .env
  done
  # Plain HTTP on :80 inside the codespace; GitHub's port forwarding adds HTTPS.
  sed -i 's/^API_HOST=.*/API_HOST=:80/; s/^GRAFANA_HOST=.*/GRAFANA_HOST=:8081/' .env
  echo "Created .env with random secrets."
fi

# Docker-in-Docker starts with the codespace; wait for it.
for _ in $(seq 1 60); do docker info > /dev/null 2>&1 && break; sleep 2; done

DC="docker compose --env-file .env --env-file deploy/versions.env -f docker-compose.yml"
DC="$DC -f docker-compose.observability.yml -f docker-compose.codespaces.yml"
$DC pull --quiet
$DC up -d --wait

# Demo data once per codespace (run scripts/seed-and-reset.sh again to reset it).
if [ ! -f .seeded ]; then
  ./scripts/seed-and-reset.sh
  touch .seeded
fi

echo
echo "HPMS is up. In the PORTS tab: port 80 = API (set Visibility to Public to share it),"
echo "port 3030 = Grafana (user admin, password GRAFANA_ADMIN_PASSWORD in .env)."
echo "API key for writes: grep ^API_KEY= .env"
