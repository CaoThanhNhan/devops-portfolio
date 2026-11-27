# 05. Docker Swarm stack with one-command deploy

A small web service, PostgreSQL and pgAdmin deployed as a Docker Swarm stack. One script covers first deploy, update, rollback and deploying on a server with no internet access.

I built this to practise a common on-premises pattern: a small web app running on servers that often cannot reach a registry. The code is written for this repository and contains nothing from an employer or client.

## Why Swarm and not Kubernetes

For one to five nodes and a handful of services, Swarm gives rolling updates, health-based rollback, overlay networking and service discovery with nothing to install beyond Docker. The trade-off is a smaller ecosystem: no operators, weaker autoscaling, fewer managed offerings. I use Kubernetes in project 01 for comparison.

## Architecture

```
            :8080                    :8081
              |                        |
        +-----v-----+            +-----v-----+
        |    app    |            |  pgadmin  |      network: public (overlay)
        | 2 replicas|            +-----+-----+
        +-----+-----+                  |
              |                        |            network: backend (overlay, internal)
              +----------+-------------+
                         |
                   +-----v-----+
                   |    db     |   postgres:18, bind mount under DATA_DIR,
                   +-----------+   no published port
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

## Drills to run and write down

1. Break the health check with `docker service update --health-cmd 'exit 1' demo_app` and watch Swarm roll back (`docker service inspect --format '{{.UpdateStatus.State}}' demo_app` ends at `rollback_completed`). Record how long it takes.
2. Kill the app container with `docker kill` while running `while true; do curl -s -o /dev/null -w "%{http_code}\n" localhost:8080; sleep 0.2; done`. Count failed requests.
3. Run `remove`, wait about 15 seconds for the overlay networks to go, then `deploy`, and confirm the rows in `items` are still there.

## Results to record

- Time for a clean first deploy: [X] s
- Failed requests during `update-app` with 2 replicas: [N]
- Time from failed update to completed rollback: [X] s

## Not verified yet

The scripts pass `bash -n` and the YAML parses. The stack has not been deployed from this repository by me yet; run the drills above before quoting numbers.
