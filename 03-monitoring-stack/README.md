# Monitoring and alerting stack

[![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/03-monitoring-stack.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/03-monitoring-stack.yml)

Prometheus, Alertmanager and Grafana for the Deploy Log service (project 01), started with one command. The dashboard and alert rules are stored as code, and every alert links to a runbook.

## What it shows

| Area | Implementation |
|---|---|
| Metrics | Prometheus scraping the application (white-box), node exporter (host) and blackbox exporter (HTTP probe from the outside) |
| Dashboard | One Grafana dashboard provisioned from files: RED metrics (rate, errors, duration) and host saturation |
| Alerts | 8 rules: service down, readiness failing, error ratio above 5%, p95 latency above 500 ms, disk almost full, disk predicted to fill within 24 hours, memory, CPU |
| Alert routing | Grouping, repeat intervals by severity, one inhibition rule (a disk that is almost full mutes its own 24-hour prediction). No notification destination is configured yet |
| Operations | Four runbooks that an on-call engineer can follow step by step |
| Hygiene | Pinned image versions, UI ports bound to localhost, credentials in `.env` outside git |

## How the pieces connect

```mermaid
flowchart LR
  app["Deploy Log app"] -->|"/metrics"| prom["Prometheus"]
  node["node exporter"] -->|"host metrics"| prom
  bb["blackbox exporter"] -->|"probes /readyz from outside"| app
  bb --> prom
  prom -->|"8 alert rules"| am["Alertmanager"]
  am -->|"grouping and inhibition"| rcv["receiver, none configured yet"]
  prom --> graf["Grafana dashboard, provisioned from files"]
```

## Run it

```bash
# 1. Build the application image from project 01
docker build -t deploylog:local ../01-cicd-k8s-webapp

# 2. Start the stack
cp .env.example .env          # then change the Grafana password
docker compose up -d
```

- Grafana: http://localhost:3000 (folder "Deploy Log")
- Prometheus: http://localhost:9090/alerts
- Alertmanager: http://localhost:9093

## Incident drills

Three ways to break the stack on purpose and see which alert answers.

| Drill | How to trigger | Expected alert |
|---|---|---|
| Service outage | `docker compose stop app` | `ServiceDown` after about 1 minute, `ReadinessProbeFailing` after about 2 |
| Error spike | `docker compose exec app rm /tmp/deploylog.db`, then call `/api/deployments` in a loop for 6 minutes (every call returns 500). Recover with `docker compose restart app` | `HighErrorRate` |
| Disk filling | `fallocate -l 5G /tmp/fill.img` on a small VM, remove it afterwards | `DiskAlmostFull` |

## Design decisions

- **Alert on symptoms first.** Error ratio, latency and probe failure describe what users feel. Host alerts are warnings that explain causes.
- **`for:` on every rule.** A single failed scrape does not page anyone.
- **`predict_linear` for disk.** A warning a day ahead is more useful than a page when the disk is already full.
- **Ratios, not counts.** A 5% error ratio means the same at 10 and at 10,000 requests per second.

## What CI checks on every push

1. `promtool check config` accepts `prometheus.yml` and all 8 rules in `alerts.yml`.
2. `amtool check-config` accepts the Alertmanager routing, including the inhibition rule.
3. The app image is built from project 01 and the whole stack starts with `docker compose up -d`.
4. Within a few scrapes all four targets report `up == 1` and the blackbox probe of `/readyz` reports `probe_success == 1`.
5. Prometheus has loaded the rules and lists exactly one active Alertmanager.
6. Grafana is healthy and has provisioned the dashboard from the files in this folder.

The whole job takes about 45 seconds on a GitHub-hosted runner.

## Not verified

- No alert is made to fire in CI. The three drills above are manual, and I have not recorded detection times for them yet.
- There are no screenshots of the dashboard or of a firing alert in this README yet.
- Alertmanager has no receiver, so nothing has ever been delivered anywhere.
- The node exporter needs a Linux host or WSL2 to report real host metrics. On Docker Desktop it reports the Docker VM.
