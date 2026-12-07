#!/usr/bin/env bash
# Guide §13.3: 10 parallel bookings of the same room and dates. Expected: 1 x 201, 9 x 409.
# usage: ./concurrency-demo.sh <base-url> <api-key> <guest-id> <room-id> <check-in> <check-out>
#   ./concurrency-demo.sh https://api.example.com "$API_KEY" \
#     30000000-0000-4000-8000-000000000002 20000000-0000-4000-8000-000000000101 2027-01-05 2027-01-06
set -euo pipefail
[ $# -eq 6 ] || { sed -n '3,5p' "$0"; exit 2; }
URL=$1; KEY=$2; GUEST=$3; ROOM=$4; IN=$5; OUT=$6
RUN=$(date +%s) # fresh keys every run: the same Idempotency-Key is a replay, not a conflict
BODY=$(printf '{"guestId":"%s","roomId":"%s","checkIn":"%s","checkOut":"%s"}' "$GUEST" "$ROOM" "$IN" "$OUT")
seq 10 | xargs -P10 -I{} curl -s -o /dev/null -w '%{http_code}\n' -X POST "$URL/reservations" \
  -H "X-Api-Key: $KEY" -H "Idempotency-Key: demo-$RUN-{}" -H 'Content-Type: application/json' -d "$BODY" \
  | sort | uniq -c
# expected output:
#   1 201
#   9 409
