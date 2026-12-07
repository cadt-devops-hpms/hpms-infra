#!/usr/bin/env bash
# Clones every service repo next to hpms-infra, so docker-compose.dev.yml can build them.
set -euo pipefail
ORG=${ORG:-cadt-devops-hpms}
cd "$(dirname "$0")/../.."
for r in hpms-guest-service hpms-room-service hpms-reservation-service hpms-cleaning-service; do
  [ -d "$r" ] || git clone "https://github.com/$ORG/$r.git"
done
