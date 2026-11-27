# 05. Docker Swarm stack with one-command deploy

[![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/05-swarm-stack-deploy.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/05-swarm-stack-deploy.yml)

A small web service, PostgreSQL and pgAdmin deployed as a Docker Swarm stack. One script covers first deploy, update, rollback and deploying on a server with no internet access.

I built this to practise a common on-premises pattern: a small web app running on servers that often cannot reach a registry. The code is written for this repository and contains nothing from an employer or client.

## Why Swarm and not Kubernetes

For one to five nodes and a handful of services, Swarm gives rolling updates, health-based rollback, overlay networking and service discovery with nothing to install beyond Docker. The trade-off is a smaller ecosystem: no operators, weaker autoscaling, fewer managed offerings. I use Kubernetes in project 01 for comparison.

## Architecture

```mermaid
flowchart TB
  u(["clients"]) -->|":8080"| app
  a(["admin"]) -->|":8081"| pga
  subgraph pubnet ["overlay network: public"]
    app["app, 2 replicas"]
    pga["pgadmin"]
  end
  subgraph backnet ["overlay network: backend, internal"]
    db[("db: postgres 18, no published port")]
  end
  app --> db
  pga --> db
  db --- data[/"bind mount under DATA_DIR"/]
```

- The database has no published port and sits on an internal overlay network.
- The app updates start-first: a new task must pass its health check before an old one stops. A failed update rolls back by itself.
- Data lives in bind mounts under `DATA_DIR`, so `remove` never deletes it.

## Run it

Needs Docker Engine 24 or newer on Linux (or WSL2).

```bash
cp .env.swarm.example .env.swarm     # then change the passwords
chmod +x deploy.sh
./deploy.sh deploy
curl -s localhost:8080/api/health     # process is alive
curl -s localhost:8080/api/ready      # database answers too
./deploy.sh status
```

Update and roll back:

```bash
# set APP_IMAGE=swarm-demo:2 and APP_VERSION=2 in .env.swarm
./deploy.sh update-app
./deploy.sh rollback
```

Offline deploy, for a server without internet:

```bash
./deploy.sh save-images                 # on a machine with internet
scp -r . user@server:/opt/swarm-demo         # includes images/
./deploy.sh deploy-offline              # on the server; verifies the checksum first
```

## Problems this setup already handles

| Symptom | Cause | Fix in this repo |
|---|---|---|
| `db` restarts, log says data directory in unexpected place | PostgreSQL 18 images moved data to `/var/lib/postgresql/<major>/docker` | Mount the parent directory `/var/lib/postgresql` |
| `db` or `pgadmin` exits with permission denied | Bind-mount folder owned by root; images run as uid 70 and 5050 | `prepare_host` sets ownership before deploy |
| App starts before the database resolves | Service DNS is not ready the instant a task starts | Restart policy, fixed network alias, separate `/api/ready` endpoint for the database check |
| Port already allocated | Another service owns 8080 or 8081 | Ports come from the env file |
| Service stuck at 0/1 with "no suitable node" | Placement constraint without a labelled node | `prepare_host` labels the data node |

## Drills

1. Break the health check with `docker service update --health-cmd 'exit 1' demo_app` and watch Swarm roll back (`docker service inspect --format '{{.UpdateStatus.State}}' demo_app` ends at `rollback_completed`).
2. Kill the app container with `docker kill` while running `while true; do curl -s -o /dev/null -w "%{http_code}\n" localhost:8080; sleep 0.2; done`. Count failed requests.
3. Run `remove`, wait about 15 seconds for the overlay networks to go, then `deploy`, and confirm the rows in `items` are still there.

## What CI checks on every push

1. `shellcheck` passes on `deploy.sh`, and `node --check` on the app.
2. `./deploy.sh deploy` runs on a single-node swarm on the runner: swarm init, data folders with the right owners, node label, image build, stack deploy, wait for 2 of 2 replicas.
3. `/api/ready` returns 200, which means the app resolved `demo-db` and queried PostgreSQL over the internal overlay network.
4. While `./deploy.sh update-app` rolls the service, a loop requests `/api/health` twice a second. The job fails if one request fails. The last run recorded 0 failed requests.
5. `./deploy.sh rollback` completes and the service spec is back to `APP_VERSION=1`.
6. The health check is replaced with one that always fails. Swarm must end in `rollback_completed` on its own, and the service must still answer.
7. A third row is written to `items`. `./deploy.sh save-images` exports all three images to one archive with a checksum.
8. The stack is removed and the three images are deleted from the host, to stand in for a server that has never pulled them.
9. `./deploy.sh deploy-offline` verifies the checksum, loads the archive and deploys with `--resolve-image never`. `/api/ready` must report 3 rows, so the data outlived the stack.

## Measured

| What | Value | Where from |
|---|---|---|
| First deploy, from `swarm init` to 2 of 2 replicas | about 20 s | CI, images already pulled for the build |
| Failed requests during `update-app` with 2 replicas | 0 | CI, one request every 0.5 s |
| Manual rollback until the service converged | about 70 s | CI, stop-first rollback of 2 tasks |
| Failing health check until Swarm finished rolling back by itself | 30 s | CI, health interval 5 s, 2 retries |
| Size of the offline image archive | 344 MB | `save-images` in CI: app, postgres:18-alpine, pgadmin4 |

## Not verified

- More than one node. Placement constraints, the routing mesh across nodes and a node failure are untested.
- The offline path is tested on the machine that built the archive, with the images deleted first. It has not been copied to a second machine that really has no internet.
- Drill 2 above (killing a container under load and counting failed requests).
