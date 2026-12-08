#!/usr/bin/env bash
# Guide §14.1: wipe demo data and seed fixed IDs (rooms 101 + 102, two guests), so the Postman
# collection stays valid across resets. Run from anywhere:
#   ./scripts/seed-and-reset.sh            Docker Compose (laptop, Codespaces)
#   ./scripts/seed-and-reset.sh --render   Render: the Neon databases in render-secrets.env
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-compose}"
if [ "$MODE" = "--render" ]; then
  SECRETS="${SECRETS:-render-secrets.env}"   # relative to hpms-infra/, like neon-setup.sh writes it
  [ -f "$SECRETS" ] || { echo "$SECRETS not found: scripts/neon-setup.sh writes it." >&2; exit 1; }
  case "$SECRETS" in /*) ;; *) SECRETS="./$SECRETS" ;; esac   # `.` needs a path, not a bare name
  set -a
  # shellcheck source=/dev/null
  . "$SECRETS"
  set +a
  # guest_db -> GUEST_DATABASE_URL. Passed by name (-e DBURL), so the password stays out of `ps`.
  psqlf() {
    local var; var="$(echo "${1%_db}" | tr '[:lower:]' '[:upper:]')_DATABASE_URL"
    DBURL="${!var}" docker run --rm -i -e DBURL postgres:16-alpine \
      sh -c 'psql "$DBURL" -v ON_ERROR_STOP=1 -q'
  }
else
  DC="docker compose --env-file .env --env-file deploy/versions.env -f docker-compose.yml"
  psqlf() { $DC exec -T postgres psql -U postgres -v ON_ERROR_STOP=1 -q -d "$1"; }
fi

# Each block runs only once the service has migrated its tables, so the script also works
# before every service is deployed.
psqlf reservation_db <<'SQL'
DO $$ BEGIN
  IF to_regclass('public."Reservation"') IS NOT NULL THEN
    TRUNCATE room_allocations, "Reservation", "ProcessedEvent" CASCADE;
  ELSE RAISE NOTICE 'reservation_db: not migrated yet, skipped'; END IF;
END $$;
SQL

psqlf cleaning_db <<'SQL'
DO $$ BEGIN
  IF to_regclass('public."Task"') IS NOT NULL THEN
    TRUNCATE "Task";
  ELSE RAISE NOTICE 'cleaning_db: not migrated yet, skipped'; END IF;
END $$;
SQL

psqlf room_db <<'SQL'
TRUNCATE "RoomStatusHistory", "ProcessedEvent", "Room", "RoomType" CASCADE;
INSERT INTO "RoomType" (id, code, name, "baseRatePerNight", "maxOccupancy", amenities)
VALUES ('10000000-0000-4000-8000-000000000001', 'STD', 'Standard', 45.00, 2, '["wifi", "ac"]');
INSERT INTO "Room" (id, "roomNumber", floor, "roomTypeId", status, "updatedAt") VALUES
  ('20000000-0000-4000-8000-000000000101', '101', 1, '10000000-0000-4000-8000-000000000001', 'AVAILABLE_CLEAN', now()),
  ('20000000-0000-4000-8000-000000000102', '102', 1, '10000000-0000-4000-8000-000000000001', 'AVAILABLE_CLEAN', now());
SQL

psqlf guest_db <<'SQL'
TRUNCATE "LoyaltyTransaction", "ProcessedEvent", "Guest" CASCADE;
INSERT INTO "Guest" (id, "fullName", email, phone, tier, "loyaltyPointsBalance", "lifetimePoints", "updatedAt") VALUES
  ('30000000-0000-4000-8000-000000000001', 'Sok Dara', 'dara@example.com', '+855 12 000 001', 'BRONZE', 0, 0, now()),
  ('30000000-0000-4000-8000-000000000002', 'Chan Sophea', 'sophea@example.com', '+855 12 000 002', 'BRONZE', 0, 0, now());
SQL

# Leftover events from the last rehearsal, and dead letters (every *.dlq must be 0 before the demo).
if [ "$MODE" = "--render" ]; then
  echo "RabbitMQ is CloudAMQP here: check its RabbitMQ Manager > Queues, every *.dlq should be 0."
else
  for q in room-service.q cleaning-service.q guest-service.q \
           room-service.dlq cleaning-service.dlq guest-service.dlq; do
    $DC exec -T rabbitmq rabbitmqctl purge_queue "$q" > /dev/null 2>&1 || echo "  (queue $q not declared yet, skipped)"
  done
fi
echo 'Reset: rooms 101 + 102 AVAILABLE_CLEAN, guests Sok Dara + Chan Sophea with 0 points.'
