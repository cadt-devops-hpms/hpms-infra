#!/usr/bin/env bash
# One-time setup of the four HPMS databases on Neon (the Render deployment), the same way
# infra/postgres/init-databases.sh does it under Docker Compose: one role and one database per
# service, the role owns its database, and nobody else can connect to it.
#
#   ./scripts/neon-setup.sh
#
# It asks for the connection string of your Neon project's owner role (Neon dashboard > Connect,
# role neondb_owner, connection pooling OFF), so the secret never lands in your shell history.
# It generates a password per role and writes the four DATABASE_URLs to render-secrets.env
# (git-ignored, readable only by you). Paste each one into the matching Render service; keep the
# file for ./scripts/seed-and-reset.sh --render.
# psql runs in a throwaway postgres container, so nothing needs installing.
set -euo pipefail
cd "$(dirname "$0")/.."   # render-secrets.env always lands in hpms-infra/ (git-ignored)

OUT="${OUT:-render-secrets.env}"
PG_IMAGE="${PG_IMAGE:-postgres:16-alpine}"

if [ -z "${NEON_OWNER_URL:-}" ]; then
  read -rsp "Neon owner connection string (input hidden): " NEON_OWNER_URL
  echo
fi

# Accept the bare URL or Neon's snippets (psql '...', quotes, spaces): keep only the URL.
NEON_OWNER_URL="$(printf '%s' "$NEON_OWNER_URL" | grep -oE "postgres(ql)?://[^'\" ]+" | head -n 1 || true)"
# postgresql://user:password@host[:port]/db?params  ->  libpq variables (not visible in `ps`).
re='^postgres(ql)?://([^:/@]+):([^@]+)@([^/:?]+)(:([0-9]+))?/([^?]+)'
if ! [[ "$NEON_OWNER_URL" =~ $re ]]; then
  echo "No postgresql://user:password@host/db URL in what you pasted. Your clipboard probably holds" >&2
  echo "something else: click Copy snippet in Neon's Connect dialog again, then rerun." >&2
  exit 1
fi
export PGUSER="${BASH_REMATCH[2]}" PGPASSWORD="${BASH_REMATCH[3]}" PGHOST="${BASH_REMATCH[4]}"
export PGPORT="${BASH_REMATCH[6]:-5432}" PGDATABASE="${BASH_REMATCH[7]}"
export PGSSLMODE="${PGSSLMODE:-require}"

# Runs the SQL on stdin.
run_sql() {
  docker run --rm -i --network "${PG_NETWORK:-bridge}" \
    -e PGUSER -e PGPASSWORD -e PGHOST -e PGPORT -e PGDATABASE -e PGSSLMODE \
    "$PG_IMAGE" psql -v ON_ERROR_STOP=1 -q
}

[ -e "$OUT" ] && { echo "$OUT already exists: delete it first if you really want to start again." >&2; exit 1; }
umask 077
: > "$OUT"

for svc in guest room reservation cleaning; do
  role="${svc}_user" db="${svc}_db"
  password="$(openssl rand -hex 24)"
  # The owner role (neondb_owner) is not a real superuser. It may create roles, and since
  # Postgres 16 it must also be a member of a role to make that role a database's owner.
  run_sql <<SQL
CREATE ROLE $role LOGIN PASSWORD '$password';
GRANT $role TO CURRENT_USER;
CREATE DATABASE $db OWNER $role;
REVOKE CONNECT ON DATABASE $db FROM PUBLIC;
SQL
  echo "${svc^^}_DATABASE_URL=postgresql://$role:$password@$PGHOST:$PGPORT/$db?sslmode=require" >> "$OUT"
  echo "created $db (owner $role)"
done

echo "Done. The four DATABASE_URLs are in $OUT: paste each into its Render service."
echo "Keep the file (git-ignored, only you can read it): ./scripts/seed-and-reset.sh --render uses it."
echo "(reservation-service creates the btree_gist extension itself in its first migration.)"
