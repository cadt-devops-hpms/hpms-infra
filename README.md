# hpms-infra

Runs HPMS: the 4 service images, PostgreSQL, RabbitMQ, the Caddy gateway and the observability
stack. It also deploys to the VM and owns the event contracts (guide §9–§14).

```
Internet ── Caddy :443 (TLS, X-Request-ID, X-Api-Key on writes)
              ├─ /guests*              → guest-service:3001        ┐
              ├─ /rooms*, /room-types* → room-service:3002         │  Postgres 16 (1 DB + 1 role each)
              ├─ /reservations*        → reservation-service:3003  │  RabbitMQ 4 (topic exchange hpms.events)
              └─ /tasks*               → cleaning-service:3004     ┘
            grafana.<domain> → Grafana ← Prometheus (services, cAdvisor, RabbitMQ) + Loki ← Alloy (container logs)
```

## Layout

| Path | What |
|---|---|
| `docker-compose.yml` | The VM stack, from Docker Hub images. Only Caddy publishes public ports. |
| `docker-compose.dev.yml` | Laptop override: builds the sibling repos and opens 3001–3004, 8080 and 5672. |
| `docker-compose.observability.yml` | Prometheus, cAdvisor, Loki, Alloy, Grafana. |
| `Caddyfile` | Routing, request IDs, API key on `POST/PUT/PATCH/DELETE`. The key is removed from access logs. |
| `infra/postgres/init-databases.sh` | 4 databases, 4 roles, each role can connect only to its own DB. Also creates `btree_gist`. |
| `infra/{rabbitmq,prometheus,loki,alloy,grafana}` | Config. Grafana provisions both datasources and the **HPMS Overview** dashboard. |
| `contracts/` | `contracts.ts` (copy into each service) and one JSON Schema per routing key. |
| `deploy/versions.env` | The image tag per service. Its git history is the deploy history. |
| `scripts/` | `clone-all.sh`, `seed-and-reset.sh`, `concurrency-demo.sh` |
| `tests/smoke.postman_collection.json` | 5 smoke requests that are safe to repeat; run after every deploy. |
| `.github/workflows/deploy.yml` | Records the SHA, deploys over SSH, then runs the smoke tests (§10.3). |
| `.github/workflows/validate.yml` | PR check for compose, Caddyfile, Prometheus, Alloy, shellcheck, schemas and JSON. |

## Run it on a laptop

```bash
./scripts/clone-all.sh                       # service repos as siblings of hpms-infra
cp .env.example .env                         # then: API_HOST=:8080 GRAFANA_HOST=:8081 and a real
                                             # `openssl rand -hex 16` for every password
DC="docker compose -f docker-compose.yml -f docker-compose.dev.yml -f docker-compose.observability.yml"
$DC up -d --build --wait
./scripts/seed-and-reset.sh
curl -s localhost:8080/rooms                 # through Caddy
curl -s localhost:3002/health                # straight to a service
```

- **URLs:**
  - Swagger: `localhost:8080/{guests,rooms,tasks,reservations}/docs`.
  - Grafana: `localhost:3030`, user `admin`.
  - RabbitMQ UI: `localhost:15672`, user `hpms`.
  - Prometheus: `localhost:9090`.
- **Repo in a different folder:** set `GUEST_SERVICE_SRC=../guest-service` (or the matching
  `*_SRC` variable) in `.env`.
- **Run only some services:** name them, e.g. `$DC up -d --wait caddy postgres rabbitmq guest-service`.
- **Port conflict:** Postgres uses `127.0.0.1:5432`. Stop any other local Postgres on that port first.

## Run it in GitHub Codespaces (free, no VM)

**Code → Codespaces → Create codespace on main.** On start, `scripts/codespace-up.sh` creates a
`.env` with random secrets, pulls the images pinned in `deploy/versions.env` from Docker Hub,
starts everything and seeds the demo data once.

- **API:** the PORTS tab, port 80 → `https://<codespace>-80.app.github.dev/rooms`. Set its
  Visibility to Public to share it.
- **Grafana:** port 3030, user `admin`, password `GRAFANA_ADMIN_PASSWORD` in `.env`.
- **API key for writes:** `grep ^API_KEY= .env`.
- **New releases:** `git pull && ./scripts/codespace-up.sh` (pulls the tags CI recorded).
- The codespace stops when idle and restarts the stack on its next start. It counts against the
  account's free Codespaces hours.

## The VM (guide §11)

1. Do the one-time setup (§11.2): install Docker, create the `deploy` user, set up `ufw` (SSH, 80
   and 443 only) and add 2 GB of swap.
2. Create `/opt/hpms/.env` from `.env.example` with real values and `chmod 600` it.
3. Add the secrets and variables:

   | Where | Name |
   |---|---|
   | org secrets | `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`, `INFRA_DISPATCH_TOKEN` |
   | org variable | `DOCKERHUB_NAMESPACE` |
   | this repo, secrets | `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`, `API_KEY` |
   | this repo, variable | `API_HOST` |

4. Actions → **deploy** → Run workflow → `service: all`.
5. Check that `curl -s https://api.<domain>/rooms` returns JSON and `docker compose ps` shows everything healthy.

Private UIs go through an SSH tunnel:

```bash
ssh -N -L 15672:127.0.0.1:15672 -L 9090:127.0.0.1:9090 -L 3030:127.0.0.1:3030 deploy@<vm-ip>
```

## Deploy and rollback

A service merges to `main`. Its CI then:

1. pushes `<hub>/hpms-<svc>:<sha>`;
2. sends `service-released` with `{service, sha}` to this repo;
3. `deploy.yml` validates both values, commits `deploy: <svc> @ <sha7>` to `deploy/versions.env`,
   copies the files to `/opt/hpms`, and pulls and restarts that one service;
4. it runs the smoke collection against `https://$API_HOST`.

A push to `main` that changes the compose files, the `Caddyfile` or `infra/**` redeploys everything.

**Rollback:** revert the `deploy:` commit, then run the workflow with `service: all`. Or run it for
one service with an older SHA.

## Demo (guide §14)

```bash
./scripts/seed-and-reset.sh   # rooms 101 + 102 AVAILABLE_CLEAN, Sok Dara + Chan Sophea at 0 points, queues empty
./scripts/concurrency-demo.sh https://api.<domain> "$API_KEY" \
  30000000-0000-4000-8000-000000000002 20000000-0000-4000-8000-000000000101 <+30d> <+31d>   # 1× 201, 9× 409
docker compose exec postgres psql -U guest_user -d room_db                                   # permission denied
```

- **Find one request:** in Grafana → Explore → Loki, run `{container=~".+"} |= "<correlationId>"`.
  It shows the Caddy, reservation-service and guest-service lines for that request.
- **Only one service, by field:** `{service="reservation-service"} | json | correlationId="…"`.
- **Failures:** `{level=~"warn|error"}`.

## Event contracts

The source of truth is `contracts/contracts.ts` and `contracts/events/<routing-key>.v1.json`.

- **Freezing v1:** tag it with `git tag contracts-v1.0.0`.
- **Safe change:** adding an optional field.
- **Breaking change:** removing or renaming a field means `version: 2`. Consumers accept both
  versions until every producer has moved.
- **Copies:** each service keeps a copy in `src/common/events/contracts.ts`.

## Notes

- **cAdvisor is pinned to `0.61.1` from `ghcr.io/google/cadvisor`, not v0.49.1 from the guide.**
  Under Docker 29, v0.49.1 sees no containers ("failed to identify the read-write layer ID").
  Docker 29 is what `get.docker.com` installs, and it uses the containerd image store, so
  dashboard panel 6 would be empty.
- **Logs:** Alloy turns only `service` and `level` into Loki labels. `correlationId` stays in the
  log line; a label per request would create millions of streams.
- **What `seed-and-reset.sh` skips:** a database whose service hasn't migrated yet, and queues that
  don't exist yet. It also purges the `*.dlq` queues.
