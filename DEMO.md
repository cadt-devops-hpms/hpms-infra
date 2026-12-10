# HPMS presentation and live demo

The talk is 10 minutes with 12 slides (`Report/HPMS_Presentation.pptx`, speaker notes on every
slide). The live parts run in four places:

| What | Where | Address |
|---|---|---|
| The API (live demo, slide 10 steps 1–7) | Render, 4 web services | `https://hpms-<service>-service.onrender.com` (guest, room, reservation, cleaning) |
| API docs | Swagger UI of each service | `…/guests/docs`, `…/rooms/docs`, `…/reservations/docs`, `…/tasks/docs` |
| Monitoring and error investigation (slide 10 step 8, slide 11) | Docker Compose on the laptop | Grafana `http://localhost:3030`, API through Caddy `http://localhost:8080` |
| Pipeline (slide 8) | GitHub Actions, Docker Hub | `github.com/cadt-devops-hpms/<repo>/actions`, `hub.docker.com/u/sonnevaly` |

Never put the API key or a password on a slide, in a screenshot or in the chat.

## 0. Who shows what

| Slide | Speaker | Time | Show live |
|---|---|---|---|
| 1–3 Title, problem, architecture | 1 | 2 min | – |
| 4–7 Services, stack, check-out events, highlights | 2 | 2 min 45 s | – |
| 8 CI/CD | 3 | 1 min | Actions: a green run with the jobs **test** and **build-push**; Docker Hub: the commit-SHA tags (§1 tabs 1–2) |
| 9 Deployment | 3 | 45 s | Render dashboard with the four services **Live**, then one Swagger page (tabs 3–4) |
| 10 Live demo | 4 | 2 min 30 s | Postman on Render (§2), then the error in Grafana (§4) |
| 11 Observability | 4 | 45 s | Grafana **HPMS Overview** (§4) |
| 12 Results and links | 4 | 30 s | – |

## 1. One hour before

1. **Wake the four Render services.** A free service sleeps after 15 idle minutes and its first
   request takes about a minute. Every line must say 200 (fish; for bash write
   `for s in …; do …; done`):
   ```
   for s in guest room reservation cleaning; curl -s -o /dev/null -m 120 -w "$s %{http_code}\n" https://hpms-$s-service.onrender.com/health; end
   ```
   Run it again 5 minutes before the talk.
2. **Reset the Render data:** `./scripts/seed-and-reset.sh --render`. Rooms 101 and 102 are
   `AVAILABLE_CLEAN`; Sok Dara and Chan Sophea have 0 points.
3. **Start the local stack** (in hpms-infra):
   ```bash
   docker compose -f docker-compose.yml -f docker-compose.dev.yml -f docker-compose.observability.yml up -d --wait
   ./scripts/seed-and-reset.sh
   ```
   Give the dashboard some traffic (16 requests, 31 checks, all must pass), then reset again:
   ```bash
   docker run --rm --network host -v "$PWD/tests:/etc/newman:ro" postman/newman:6-alpine run demo.postman_collection.json --env-var baseUrl=http://localhost:8080 --env-var apiKey="$(grep '^API_KEY=' .env | cut -d= -f2-)"
   ./scripts/seed-and-reset.sh
   ```
4. **Postman** (first time only): **Import** → file `tests/demo.postman_collection.json`. Click the
   collection **HPMS live demo** → **Variables** and set:

   | Variable | Value |
   |---|---|
   | `guestUrl` | `https://hpms-guest-service.onrender.com` |
   | `roomUrl` | `https://hpms-room-service.onrender.com` |
   | `reservationUrl` | `https://hpms-reservation-service.onrender.com` |
   | `cleaningUrl` | `https://hpms-cleaning-service.onrender.com` |
   | `apiKey` | the Render key: `grep '^API_KEY=' render-secrets.env \| cut -d= -f2- \| wl-copy`, then paste |

   No `/` at the end of a URL. `baseUrl` is not used on Render. Press **Ctrl+S**; keep the
   workspace private. Rehearse once with **Run collection**, then reset the Render data (step 2).
5. **Open the tabs, in this order:**
   1. `github.com/cadt-devops-hpms/hpms-reservation-service/actions`, open the latest green run
   2. `hub.docker.com/r/sonnevaly/hpms-reservation-service/tags`
   3. the Render dashboard (four services, all **Live**)
   4. `https://hpms-reservation-service.onrender.com/reservations/docs`
   5. Postman
   6. Grafana `http://localhost:3030`, user `admin`, password from
      `grep '^GRAFANA_ADMIN_PASSWORD=' .env | cut -d= -f2- | wl-copy` → Dashboards → **HPMS Overview**,
      time range *Last 15 minutes*
   7. a terminal in hpms-infra for §4

IDs used below:

| What | ID |
|---|---|
| Guest Chan Sophea | `30000000-0000-4000-8000-000000000002` |
| Room 101 | `20000000-0000-4000-8000-000000000101` |
| Room 102 | `20000000-0000-4000-8000-000000000102` |
| Room type Standard ($45 a night) | `10000000-0000-4000-8000-000000000001` |

## 2. The demo in Postman (slide 10, steps 1–7, about 2 minutes)

Open the requests of **HPMS live demo** one by one and click **Send**. Each request saves the IDs
the next one needs and picks a fresh `Idempotency-Key` and a random future night, so the demo can
be repeated without a reset. The **Test Results** tab under each response shows what was checked.

| # | Request | Show the audience | Say |
|---|---|---|---|
| 01 | Write without API key | **401** | "Every write needs the API key. On Render each service checks it itself; locally the Caddy gateway does." |
| 02 | Room 102 is clean | `AVAILABLE_CLEAN` | Starting state. |
| 03 | Guest points before | balance (Console: name, points, tier) | |
| 04 | Book room 102 | **201**, `CONFIRMED`, `totalAmount: "45"` | "Reservation asked guest-service whether the guest exists and room-service for the rate." |
| 05 | Same request again | **200**, header `Idempotent-Replayed: true`, same `id` | "A retry never creates a second booking." |
| 06 | Another booking, same night | **409** | "A PostgreSQL exclusion constraint refuses overlapping bookings, even at the same millisecond." |
| 07 | Check in | `CHECKED_IN` | "Reservation answers at once, then sends the event `reservation.checked_in` to room-service in the background." |
| 08 | Room 102 | **`OCCUPIED`** | "Nobody set the room by hand: room-service reacted to the event." |
| 09 | Check out | `CHECKED_OUT` | "One event, three services react:" |
| 10 | Room 102 | **`DIRTY`** | room-service |
| 11 | Cleaning task | **CHECKOUT_CLEANING**, **HIGH** | cleaning-service |
| 12 | Guest points | **+45** | guest-service, 1 point per USD |
| 13–15 | Assign, start, finish cleaning | `IN_PROGRESS`, `COMPLETED` | "Housekeeping uses the same API." |
| 16 | Room 102 | **`AVAILABLE_CLEAN`** | "The room can be sold again: full cycle done." |

### Your own data: `tests/demo-custom.postman_collection.json`

The same story with values you type in the collection's **Variables** tab (set the four URLs
and `apiKey` as in §1 step 4, then **Ctrl+S**):

| Variable | Example | Notes |
|---|---|---|
| `guestName` | `Son Nevaly` | 2–100 characters |
| `guestEmail` | `nevaly.demo@example.com` | A new email registers a new guest; an existing one reuses that guest |
| `guestPhone` | `+855 12 345 678` | 7–20 digits, may start with `+` |
| `roomNumber` | `101` or `102` | Must be `AVAILABLE_CLEAN` |
| `checkIn`, `checkOut` | `2027-08-01`, `2027-08-04` | Leave **both** empty for a random free night |
| `staffName` | `Dara` | The cleaner in steps 15–17 |

Requests 00–18: 00 checks the API is reachable, 02 registers your guest, 04 picks your room,
05 checks it is free on your dates; the rest is the same flow as above. Points earned = the total
price (3 nights × $45 → 135). If 05 fails, those dates are taken: change them.

## 3. The same demo in Swagger (if Postman is not available)

Open the four Swagger pages: rooms (tab 1), reservations (tab 2), tasks (tab 3) and guests (tab 4),
at `https://hpms-<service>-service.onrender.com/<resource>/docs`. In tabs 1, 3 and 4 click
**Authorize**, paste the API key, **Authorize**, **Close**; leave tab 2 unauthorised until 3.1.
In Swagger: open an endpoint, click **Try it out**, fill in the fields, click **Execute**.

1. **Tab 2, not yet authorised:** `POST /reservations` with any body → **401**
   `Missing or invalid X-Api-Key`. Then **Authorize** tab 2.
2. **Tab 1:** `GET /rooms` → both rooms `AVAILABLE_CLEAN`.
3. **Tab 2:** `POST /reservations`, header `Idempotency-Key` = `demo-1`, body (a free night):
   ```json
   {
     "guestId": "30000000-0000-4000-8000-000000000002",
     "roomId": "20000000-0000-4000-8000-000000000102",
     "checkIn": "YYYY-MM-DD",
     "checkOut": "YYYY-MM-DD"
   }
   ```
   → **201**, `CONFIRMED`, `totalAmount` `"45"`. **Copy the reservation `id`.**
4. **Tab 2:** **Execute** again with `demo-1` → **200**, the same reservation, header
   `Idempotent-Replayed: true`. Change the key to `demo-2` → **409 Conflict**.
5. **Tab 2:** `POST /reservations/{id}/check-in` → `CHECKED_IN`. Tab 1: `GET /rooms/{id}` for
   room 102 → **`OCCUPIED`**.
6. **Tab 2:** `POST /reservations/{id}/check-out` → `CHECKED_OUT`. Then tab 1: room 102
   **`DIRTY`**; tab 3: `GET /tasks`, status `PENDING` → a **CHECKOUT_CLEANING** task, priority
   **HIGH** (copy its `id`); tab 4: `GET /guests/{id}` for Chan Sophea → **45** points.
7. **Tab 3:** `PATCH /tasks/{id}/assign` with `{"assignedStaffName": "Dara"}`, then
   `PATCH /tasks/{id}/start`, then `PATCH /tasks/{id}/complete` with `{"completedBy": "Dara"}`.
   Tab 1: room 102 is **`AVAILABLE_CLEAN`** again.

## 4. Monitoring and investigating an error (slide 10 step 8 and slide 11, on the laptop)

1. **Grafana → HPMS Overview** (tab 6): services up, requests per second, p95 latency, 5xx errors,
   the 409s (prevented double bookings), CPU and memory per container, event deliveries, recent
   warnings.
   > *Say:* "Prometheus scrapes every service every 15 seconds; this is one dashboard for all four."
2. **Cause an error** in the terminal (tab 7):
   ```bash
   ./scripts/error-demo.sh
   ```
   It books a room for a guest that does not exist and prints **HTTP 422**, its request ID and a
   Loki query. The client only learns "422".
3. **Find the cause:** Grafana → **Explore** → data source **Loki** → **Code**, paste the printed
   query `{container=~".+"} |= "demo-error-…"` → **Run query**. Six lines from four containers:
   Caddy received `POST /reservations`, reservation-service called room-service (200) and
   guest-service (404), and guest-service's warning says **Guest … not found**.
   > *Say:* "Every service logs JSON with the same request ID, so one search follows a request
   > through all four services and shows where it failed."
4. If time allows: query `{level="warn"}` shows every rejected request, including the 409s.

## 5. Optional: 10 bookings at the same moment

Locally (or with the Render reservation URL and the key from `render-secrets.env`):

```bash
./scripts/concurrency-demo.sh http://localhost:8080 "$(grep '^API_KEY=' .env | cut -d= -f2-)" \
  30000000-0000-4000-8000-000000000002 20000000-0000-4000-8000-000000000101 2027-01-10 2027-01-11
```

Expected: `1 201` and `9 409`. Pick other dates to run it again.

## 6. After the demo

- `./scripts/seed-and-reset.sh --render` and `./scripts/seed-and-reset.sh` reset both copies.
- Stop the local stack:
  `docker compose -f docker-compose.yml -f docker-compose.dev.yml -f docker-compose.observability.yml down`
  (the data volumes stay). The Render services fall asleep by themselves after 15 minutes.

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| First request hangs for about a minute | The Render service was asleep. Wake all four (§1 step 1). |
| Booking fails with 503 "guest-service is unavailable" (or room-service) | That service was asleep. Wake all four, then retry. |
| Postman request 08, 10 or 16 fails | The event took longer than the test waits. Send the request again. If it still fails, see RENDER.md §4 (event delivery). |
| 401 on a write (not request 01) | `apiKey` empty, wrong or not saved (Ctrl+S). On Render use the key from `render-secrets.env`, locally the one in `.env`. |
| 409 on the **first** booking | Data left from a rehearsal. Reset (§1 step 2). |
| Room still `DIRTY` at the end | The task is not `COMPLETED`. Do assign → start → complete in that order. |
| `error-demo.sh` finds nothing in Loki | Wait 10 seconds and run the query again; check the time range is *Last 15 minutes*. |
| Grafana panels empty | Time range *Last 15 minutes*; send some traffic (§1 step 3) and wait 15 seconds. |
| A local container is down | `docker ps -a --format '{{.Names}}  {{.Status}}'`, then run the `up -d --wait` command of §1 step 3 again. |

More Render problems and their fixes: [RENDER.md §4](RENDER.md#4-troubleshooting).

## 8. Backup plans

- **Render down or suspended:** run §2 against the local stack. In Postman set the four URL
  variables back to `{{baseUrl}}`, `baseUrl` to `http://localhost:8080` and `apiKey` to the key in
  `.env`. Swagger pages are at `http://localhost:8080/<resource>/docs`.
- **No internet at the venue:** everything in §2–§5 runs on the laptop the same way.
- **Laptop fails:** a GitHub Codespace on hpms-infra runs the same images (`scripts/codespace-up.sh`
  starts the stack). Make port 80 public in the Ports tab and use
  `https://<codespace-name>-80.app.github.dev` as `baseUrl`. Keep ports 5432, 9090 and 3030 private.
- **Network too slow for anything live:** show the screenshots and the speaker notes.
