# Monitoring and alerting stack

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

## Run it

```bash
# 1. Build the application image from project 01 (clone that repository next to this one)
docker build -t deploylog:local ../01-cicd-k8s-webapp

# 2. Start the stack
cp .env.example .env          # then change the Grafana password
docker compose up -d
```

- Grafana: http://localhost:3000 (folder "Deploy Log")
- Prometheus: http://localhost:9090/alerts
- Alertmanager: http://localhost:9093

## Incident drills

Practise each one, take a screenshot of the alert firing, and note how long detection took.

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

## Results to record

- Time from stopping the app to the alert firing: [X] seconds
- Screenshots of the dashboard and of a firing alert: `docs/` (add them)
- Number of drills run with a written timeline: [N]

## Verification status

The node exporter needs a Linux host or WSL2 to report real host metrics; on Docker Desktop it reports the Docker VM.

All YAML and JSON files parse. The stack has not yet been started end to end, and the rules have not been checked with `promtool check rules` (run `docker compose exec prometheus promtool check rules /etc/prometheus/alerts.yml`).
