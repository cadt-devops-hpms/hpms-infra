#!/bin/bash
# Guide §9.1: one database + one login role per service. Each role owns only its own database,
# and PUBLIC loses CONNECT, so guest_user cannot even open room_db.
# Postgres runs this only when the data volume is empty (re-run: docker compose down -v, deletes data).
set -euo pipefail

create() { # role database password
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres <<EOSQL
CREATE ROLE $1 LOGIN PASSWORD '$3';
CREATE DATABASE $2 OWNER $1;
REVOKE CONNECT ON DATABASE $2 FROM PUBLIC;
EOSQL
}

create guest_user       guest_db       "$GUEST_DB_PASSWORD"
create room_user        room_db        "$ROOM_DB_PASSWORD"
create reservation_user reservation_db "$RESERVATION_DB_PASSWORD"
create cleaning_user    cleaning_db    "$CLEANING_DB_PASSWORD"

# The overlap constraint (guide §6.2) needs btree_gist; only a superuser can create it.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname reservation_db \
  -c 'CREATE EXTENSION IF NOT EXISTS btree_gist;'
