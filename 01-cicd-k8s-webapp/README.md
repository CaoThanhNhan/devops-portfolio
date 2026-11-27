# Deploy Log: CI/CD pipeline to Kubernetes

[![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/01-cicd-k8s-webapp.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/01-cicd-k8s-webapp.yml)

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

```mermaid
flowchart LR
  dev["git push"] --> t["lint + unit tests"]
  subgraph ci ["GitHub Actions"]
    t --> b["docker build"] --> s["container smoke test"] --> v["Trivy scan"] --> p["push image tagged with the commit SHA"]
    p --> d["kubectl apply -k, then rollout status"]
    d -.->|"rollout fails"| u["rollout undo"]
  end
  d --> dep
  subgraph k8s ["Kubernetes, namespace deploylog"]
    ing["Ingress"] --> svc["Service"] --> dep["Deployment, 2 pods"] --> pg[("StatefulSet postgres")]
  end
  prom["Prometheus, project 03"] -.->|"scrapes /metrics"| dep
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

## Two workflows, and which one runs here

This project lives in a repository with seven others, so there are two workflow files:

- [`.github/workflows/01-cicd-k8s-webapp.yml`](../.github/workflows/01-cicd-k8s-webapp.yml) at the repository root is the one that runs. It tests, builds, and then releases to a throwaway [kind](https://kind.sigs.k8s.io/) cluster inside the job.
- [`.github/workflows/ci.yml`](.github/workflows/ci.yml) in this folder is the full pipeline with the Trivy gate, the push to GHCR and the deploy to a real cluster. GitHub only reads workflows from the repository root, so it does not run from here. It is what I would use if this project had its own repository and a cluster to deploy to.

## What CI checks on every push

1. `ruff` and the 9 unit tests pass.
2. The image builds, its configured user is uid 10001, and the container answers `/readyz`.
3. `kubectl kustomize k8s` renders, and `kubeconform -strict` accepts every manifest.
4. The manifests are applied to a kind cluster. PostgreSQL and both app pods become ready, and a `POST /api/deployments` followed by a `GET` returns the row.
5. An image whose process never listens is released on purpose. `rollout status` must time out, the Deployment must still report 2 ready pods, and the service must still answer.
6. `rollout undo` runs, the rollout completes, and the Deployment is back on the previous image.

Steps 5 and 6 are the reason for `maxUnavailable: 0`. Before this job existed that behaviour was a claim in this README; now a run fails if it stops being true.

## Measured

| What | Value | Where from |
|---|---|---|
| Image size | 223 MB | `docker image ls` in CI |
| Lint, tests, build and smoke test | about 25 s | job `verify` on a GitHub-hosted runner |
| Cluster, release, broken release, rollback | about 80 s | job `release-and-rollback` |

223 MB is large for a service this small. Most of it is the `python:3.12-slim` base plus the PostgreSQL driver. I have not tried a distroless or Alpine base yet.

## Not verified

- The Trivy gate, the push to GHCR and the deploy job in `ci.yml` have never run. The action version in that file should be pinned to a commit SHA before the first run.
- Nothing has been deployed to k3s or to a cluster that outlives a CI job, and the Ingress has no controller behind it in kind, so the route through Traefik is untested.
- No load test. "No failed requests during a release" is checked with a single request, not under traffic.
