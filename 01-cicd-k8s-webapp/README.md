# Deploy Log: CI/CD pipeline to Kubernetes

A small Flask and PostgreSQL service taken from source code to a running Kubernetes deployment by an automated pipeline. The application is deliberately simple. The delivery path around it is the point of the project.

## What it shows

| Area | Implementation |
|---|---|
| Containers | Multi-stage Dockerfile, non-root user, read-only root filesystem, image health check |
| CI | GitHub Actions: lint (ruff), unit tests (pytest), image build with layer cache, container smoke test |
| Security | Trivy scan that fails the build on HIGH or CRITICAL findings, secrets kept out of git |
| CD | Image pushed to GHCR under its commit SHA, one rolling update per release, `rollout undo` to the previous SHA when the rollout fails |
| Kubernetes | Deployment with readiness and liveness probes, resource requests and limits, PodDisruptionBudget, Ingress, StatefulSet for PostgreSQL |
| Observability | `/metrics` endpoint with request count, latency histogram and a business counter |

## Architecture

```
developer -> git push -> GitHub Actions
                           |- lint + unit tests
                           |- docker build -> smoke test -> Trivy scan
                           |- push ghcr.io/<owner>/<repo>:<sha>
                           '- set image tag in kustomization -> kubectl apply -k -> rollout status -> (rollout undo on failure)

Ingress (Traefik) -> Service -> Deployment deploylog (2 pods) -> StatefulSet postgres
                                        '- /metrics <- Prometheus (project 03)
```

## Run it locally

```bash
cp .env.example .env          # then change the password
docker compose up --build
curl http://localhost:8000/readyz
curl -X POST http://localhost:8000/api/deployments \
  -H 'Content-Type: application/json' \
  -d '{"service":"api","version":"1.0.0","environment":"staging"}'
curl http://localhost:8000/api/deployments
```

## Run the tests

```bash
cd app
python -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
ruff check . && pytest -q
```

## Deploy to a local cluster (k3d or k3s)

```bash
k3d cluster create demo -p "8080:80@loadbalancer"
docker build -t deploylog:local .
k3d image import deploylog:local -c demo
bash k8s/secret.example.sh                    # asks for the database password

# point the manifests at the local image, then deploy
sed -i -e 's|newName:.*|newName: deploylog|' -e 's|newTag:.*|newTag: local|' k8s/kustomization.yaml
kubectl apply -k k8s
kubectl -n deploylog rollout status deployment/deploylog
curl -H 'Host: deploylog.localtest.me' http://localhost:8080/healthz
```

`k8s/kustomization.yaml` is the one place that decides which image runs. The pipeline rewrites `newName` and `newTag` to the commit being released. To pull from GHCR instead of importing a local image, make the package public after the first pipeline run or add an image pull secret.

## Enable automatic deployment

1. Add the repository secret `KUBECONFIG_B64` (output of `base64 -w0 ~/.kube/config` for a cluster reachable from GitHub).
2. Add the repository variable `DEPLOY_ENABLED` with the value `true`.
3. Push to `main`.

## Design decisions

- **Liveness and readiness are separate.** `/healthz` never touches the database, so a database outage does not make Kubernetes restart healthy pods. `/readyz` checks the database, so traffic stops going to pods that cannot serve it.
- **`maxUnavailable: 0`.** A release never reduces serving capacity. A broken image never becomes ready, so the old pods keep serving while the pipeline runs `rollout undo` to return the Deployment to the previous commit's image.
- **No `latest` tag.** The pipeline pushes and deploys only the commit SHA, so each release is a single rollout and the previous revision is always the last released version.
- **One gunicorn worker with threads.** Prometheus counters live in process memory. Several worker processes would each report different totals, so the service scales with replicas instead.
- **The app waits for the database at start-up** (about a minute of retries) instead of crash-looping on a fresh deployment.
- **Image tag is the commit SHA.** Every running pod can be traced to a commit, and rollback is a tag change.
- **Unknown URL paths share one metric label.** This keeps scanners from creating unlimited time series.

## Results to record

Fill these in after running the project yourself. They are the numbers interviewers ask about.

- Final image size (`docker image ls`): [X] MB. For a before and after, first build a naive single-stage image on the full `python:3.12` base and note its size too.
- Pipeline duration, cold cache versus warm cache: [X] min to [Y] min
- Failed requests during a rolling update under load (`hey -z 60s`): [N]

## Verification status

The application was run under gunicorn against SQLite and against PostgreSQL 16 (including a password with special characters and the start-up retry). The 9 unit tests and lint pass, and metric totals are consistent across scrapes. YAML files parse. The Docker build, the GitHub Actions workflow and the Kubernetes manifests have not yet been executed end to end, so test the failed-rollout path on k3d before describing it in an interview: release a good image, then one whose `/readyz` fails, and check `kubectl -n deploylog rollout history deployment/deploylog`.

Before the first pipeline run, pin `aquasecurity/trivy-action` to the commit SHA of its current release. If the Trivy step reports HIGH or CRITICAL findings in the base image, rebuild on the newest `python:3.12-slim` and bump the versions in `app/requirements.txt`.
