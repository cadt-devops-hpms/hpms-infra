# HPMS live demo: GitHub Codespaces (backup plan)

The cloud deployment runs on Render: setup and demo-day steps are in [RENDER.md](RENDER.md).
The demo script below (§2, §3) is the same there, with the four Render service URLs instead of one
address. Use the codespace if Render is not available: it runs the same Docker Hub images, the
same Compose files and the full local monitoring stack (Prometheus, Loki, Grafana).

- **Codespace:** `refactored-memory` on hpms-infra (github.com/codespaces)
- **API (public):** `https://refactored-memory-v6p9gj66vwx7cxp9v-80.app.github.dev`
- **Grafana (private, opens only for the codespace owner):** port 3030 in the Ports tab

> A new codespace gets a new address: `https://<codespace-name>-80.app.github.dev`.
> Run `echo "https://${CODESPACE_NAME}-80.app.github.dev"` in its terminal to print it.

## 1. Fifteen minutes before the presentation

1. Open **github.com/codespaces** and click the codespace. A stopped codespace starts in
   about a minute; the stack starts itself. It stops again after 30 idle minutes, so set
   **github.com/settings/codespaces → Default idle timeout** to 240 minutes before demo day.
2. **Make port 80 public. GitHub resets it to private every time the codespace starts.**
   Ports tab → port 80 → Visibility → Public, or from a laptop with the GitHub CLI
   (needs `gh auth refresh -h github.com -s codespace` once):
   ```bash
   gh codespace ports visibility 80:public -c refactored-memory-v6p9gj66vwx7cxp9v
   ```
   Then check: open `<API>/rooms` in a **private browser window** (no GitHub login).
   It should show rooms 101 and 102 as JSON.
   - Shows a GitHub sign-in page: port 80 is private. See [Troubleshooting](#5-troubleshooting).
   - Shows 502: the stack is still starting. Wait one minute and refresh.
3. Reset the demo data. In the codespace terminal:
   ```bash
   ./scripts/seed-and-reset.sh
   ```
   Rooms 101 and 102 are `AVAILABLE_CLEAN`; Sok Dara and Chan Sophea have 0 points.
4. Print the two secrets you will need (never put them on a slide or in the chat):
   ```bash
   grep -E '^(API_KEY|GRAFANA_ADMIN_PASSWORD)=' .env
   ```
5. **Postman** (first time only): **Import** → **Link** →
   `https://raw.githubusercontent.com/cadt-devops-hpms/hpms-infra/main/tests/demo.postman_collection.json`
   (or import the file `tests/demo.postman_collection.json`). Then click the collection
   **HPMS live demo** → **Variables** and set:

   | Variable | Value |
   |---|---|
   | `baseUrl` | `<API>` (no `/` at the end) |
   | `apiKey` | the `API_KEY` from step 4 |

   Press **Ctrl+S**. Keep the workspace private and never commit the collection with the key in it.
6. Open two browser tabs: `<API>/reservations/docs` (to show the API docs) and Grafana
   (Ports tab → port 3030 → log in as `admin` → Dashboards → **HPMS Overview**).

IDs used below:

| What | ID |
|---|---|
| Guest Chan Sophea | `30000000-0000-4000-8000-000000000002` |
| Room 101 | `20000000-0000-4000-8000-000000000101` |
| Room 102 | `20000000-0000-4000-8000-000000000102` |
| Room type Standard ($45 a night) | `10000000-0000-4000-8000-000000000001` |

## 2. The demo in Postman (about 4 minutes)

Open the requests of **HPMS live demo** one by one and click **Send**. Each request saves the IDs
the next one needs, picks a fresh `Idempotency-Key` and a random future night, so the demo can
be repeated without resetting. The **Test Results** tab under each response shows what was
checked. (To rehearse in one go: **Run collection** → 16 requests, 31 checks, all should pass.)

| # | Request | Show the audience | Say |
|---|---|---|---|
| 01 | Write without API key | **401** | "The gateway rejects every write without a valid key." |
| 02 | Room 102 is clean | `AVAILABLE_CLEAN` | Starting state. |
| 03 | Guest points before | balance (Console: name, points, tier) | |
| 04 | Book room 102 | **201**, `CONFIRMED`, `totalAmount: "45"` | "Reservation asked guest-service whether the guest exists and room-service for the rate." |
| 05 | Same request again | **200**, header `Idempotent-Replayed: true`, same `id` | "A retry never creates a second booking." |
| 06 | Another booking, same night | **409** | "A PostgreSQL exclusion constraint refuses overlapping bookings, even at the same millisecond." |
| 07 | Check in | `CHECKED_IN` | "Reservation sends the event `reservation.checked_in` to room-service, in the background." |
| 08 | Room 102 | **`OCCUPIED`** | "Nobody set the room by hand: room-service reacted to the event." |
| 09 | Check out | `CHECKED_OUT` | "One event, three services react:" |
| 10 | Room 102 | **`DIRTY`** | room-service |
| 11 | Cleaning task | **CHECKOUT_CLEANING**, **HIGH** | cleaning-service |
| 12 | Guest points | **+45** | guest-service, 1 point per USD |
| 13–15 | Assign, start, finish cleaning | `IN_PROGRESS`, `COMPLETED` | "Housekeeping uses the same API." |
| 16 | Room 102 | **`AVAILABLE_CLEAN`** | "The room can be sold again: full cycle done." |

Then show the Swagger tab for a few seconds ("every service documents its API"), and continue
with [Observability](#38-observability-tab-5) and, if there is time, the
[concurrency test](#39-optional-10-bookings-at-the-same-moment-codespace-terminal).

### Your own data: `tests/demo-custom.postman_collection.json`

The same story with values you type in the collection's **Variables** tab (then **Ctrl+S**):

| Variable | Example | Notes |
|---|---|---|
| `guestName` | `Son Nevaly` | 2–100 characters |
| `guestEmail` | `nevaly.demo@example.com` | A new email registers a new guest; an existing one reuses that guest |
| `guestPhone` | `+855 12 345 678` | 7–20 digits, may start with `+` |
| `roomNumber` | `101` or `102` | Must be `AVAILABLE_CLEAN` |
| `checkIn`, `checkOut` | `2027-08-01`, `2027-08-04` | Leave **both** empty for a random free night |
| `staffName` | `Dara` | The cleaner in steps 15–17 |

Requests 00–18: 00 checks the API is reachable (and says clearly if the codespace is stopped or
port 80 is private), 02 registers your guest, 04 picks your room, 05 checks it is free on your
dates; the rest is the same flow as above. Points earned = the total price (3 nights × $45 → 135).
If 05 fails, those dates are taken: change them.

## 3. The same demo in Swagger (if Postman is not available)

Open `<API>/rooms/docs` (tab 1), `<API>/reservations/docs` (tab 2), `<API>/tasks/docs` (tab 3)
and `<API>/guests/docs` (tab 4). In tabs 1, 3 and 4 click **Authorize**, paste the API key,
**Authorize**, **Close**; leave tab 2 unauthorised until 3.1. Grafana is tab 5.
In Swagger: open an endpoint, click **Try it out**, fill in the fields, click **Execute**.

### 3.1 Writes need the API key (tab 2, not yet authorised)

`POST /reservations` with any body → **401** `Missing or invalid X-Api-Key`.
Then click **Authorize** in tab 2 and paste the key.

> *Say:* "Caddy, our gateway, rejects every write without a valid key before it reaches a service."

### 3.2 The rooms are clean (tab 1)

`GET /rooms` → both rooms `AVAILABLE_CLEAN`.

### 3.3 Book room 102 (tab 2)

`POST /reservations`, header `Idempotency-Key` = `demo-1`, body (today and tomorrow):

```json
{
  "guestId": "30000000-0000-4000-8000-000000000002",
  "roomId": "20000000-0000-4000-8000-000000000102",
  "checkIn": "YYYY-MM-DD",
  "checkOut": "YYYY-MM-DD"
}
```

→ **201**, `"status": "CONFIRMED"`, `"totalAmount": "45"`. **Copy the reservation `id`.**

> *Say:* "Reservation asked guest-service whether the guest exists and room-service for the rate."

### 3.4 No duplicates, no double booking (tab 2, same request)

- **Execute again** with `demo-1` → **200** with the **same** reservation and the header
  `Idempotent-Replayed: true` (idempotency).
- Change the key to `demo-2` and **Execute** → **409 Conflict**.

> *Say:* "A PostgreSQL exclusion constraint refuses two bookings of one room on overlapping dates,
> even if they arrive at the same millisecond."

### 3.5 Check in (tabs 2 and 1)

`POST /reservations/{id}/check-in` → `CHECKED_IN`.
Tab 1: `GET /rooms/{id}` with room 102 → **`OCCUPIED`**.

> *Say:* "Nobody changed the room by hand. Check-in answered at once; in the background,
> reservation sent the event `reservation.checked_in` to room-service, which reacted. A failed
> delivery is retried 3 times."

### 3.6 Check out: one event, three services react (tabs 2, 1, 3, 4)

`POST /reservations/{id}/check-out` → `CHECKED_OUT`. Then show:

| Tab | Request | Expected |
|---|---|---|
| 1 | `GET /rooms/{id}` (room 102) | **`DIRTY`** |
| 3 | `GET /tasks`, status `PENDING` | a **CHECKOUT_CLEANING** task, priority **HIGH**. **Copy its `id`.** |
| 4 | `GET /guests/{id}` (Chan Sophea) | **45** loyalty points (1 point per USD) |

### 3.7 Housekeeping cleans the room (tab 3, then tab 1)

1. `PATCH /tasks/{id}/assign`, body `{"assignedStaffName": "Dara"}`
2. `PATCH /tasks/{id}/start`
3. `PATCH /tasks/{id}/complete`, body `{"completedBy": "Dara"}`

Tab 1: room 102 is **`AVAILABLE_CLEAN`** again. The full cycle is done.

### 3.8 Observability (tab 5)

- **HPMS Overview** (time range *Last 15 minutes*): services up, requests per second, p95
  latency, the **409** you caused, CPU and memory per container, event deliveries.
- **Explore → Loki**, query `{level="warn"}` → the 409 from the double booking, logged by reservation-service.
  (The 401 never reaches a service: Caddy rejects it and logs it as an ordinary access-log line.)
- To follow one request: copy a request ID from a log line and run
  `{container=~".+"} |= "<request id>"`. It shows that request in Caddy, reservation-service,
  guest-service and room-service.

> *Say:* "Every service logs JSON with the same request ID, so one search follows a request
> across all four services."

### 3.9 Optional: 10 bookings at the same moment (codespace terminal)

```bash
API_KEY=$(grep ^API_KEY= .env | cut -d= -f2-)
./scripts/concurrency-demo.sh http://localhost "$API_KEY" \
  30000000-0000-4000-8000-000000000002 20000000-0000-4000-8000-000000000101 2027-01-10 2027-01-11
```

Expected: `1 201` and `9 409`. Pick other dates to run it again.

## 4. After the demo

- `./scripts/seed-and-reset.sh` resets the data for the next rehearsal.
- **Stop the codespace** (github.com/codespaces → `…` → Stop codespace). It sleeps by itself after
  30 idle minutes, but stopping saves the free monthly hours.

## 5. Troubleshooting

| Symptom | Fix |
|---|---|
| Every request is 404 | The codespace is stopped (idle timeout). Open it from github.com/codespaces, then make port 80 public again. |
| Address shows a GitHub sign-in page, or Postman gets HTML instead of JSON | Port 80 is private (it resets on every start). Ports tab → port 80 → Visibility → Public. Or, on a laptop with the GitHub CLI: `gh codespace ports visibility 80:public -c <codespace-name>` |
| 502 Bad Gateway | The stack is starting. Wait a minute. Still 502: run `bash scripts/codespace-up.sh` in the terminal. |
| 401 on a write (not request 01) | Postman: `apiKey` variable empty or wrong, or not saved (Ctrl+S). Swagger: the tab is not authorised. |
| Postman request 08, 10 or 16 fails | The event took longer than 1.5 s. Send the request again. |
| 409 on the **first** booking | Data left from a rehearsal. Run `./scripts/seed-and-reset.sh`. |
| Room still `DIRTY` at the end | The task is not `COMPLETED`. Do assign → start → complete in that order. |
| A container is down | `docker ps -a --format '{{.Names}}  {{.Status}}'`, then `bash scripts/codespace-up.sh`. |
| Grafana panels empty | Set the time range to *Last 15 minutes* and wait 15 seconds for the next scrape. |
| Opened port 5432 or 9090 | Those are the database and Prometheus, not web pages for the demo. Keep them **private**. |

## 6. Plan C: no internet at the venue

The same demo runs on a laptop with Docker (see [Run it on a laptop](README.md#run-it-on-a-laptop)),
with `http://localhost:8080` in place of the codespace address and Grafana on `localhost:3030`.
