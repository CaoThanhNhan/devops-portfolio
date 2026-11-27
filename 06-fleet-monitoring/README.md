# 06. Fleet monitoring for mixed Linux and Windows hosts

Prometheus and Grafana for a fleet of servers rather than one application: who is up, who is down, which disks are filling, and whose clock is wrong. Hosts are grouped by network zone and role.

This is a generic rebuild of the kind of monitoring I work with on on-premises platforms with Ubuntu and Windows Server machines. Nothing here comes from an employer or client: host names are examples and the dashboard was written for this repository.

Project 03 answers "is my service healthy?". This project answers "is my fleet healthy?".

## What is inside

| Path | Purpose |
|---|---|
| `docker-compose.yml` | Prometheus, Grafana and one local node_exporter so there is data on first start |
| `prometheus/prometheus.yml` | Two jobs (`linux`, `windows`) using file-based discovery |
| `prometheus/targets/*.yml` | The host inventory. Add a host by adding a line; no restart needed |
| `prometheus/alerts.yml` | 9 alert rules |
| `grafana/dashboards/fleet-summary.json` | Summary dashboard with a zone filter |
| `scripts/install_node_exporter.sh` | Installs node_exporter as a systemd service, online or from a local tarball |
| `scripts/Install-WindowsExporter.ps1` | Installs windows_exporter and opens the port to the Prometheus server only |

## Run it

```bash
cp .env.example .env        # change the password
docker compose up -d
```

Open Grafana at http://localhost:3000 and Prometheus at http://localhost:9090/targets.

Add a real host: install the exporter on it with the matching script, add its address to a file in `prometheus/targets/`, and wait one minute.

There is no Alertmanager here, so firing alerts show in the Prometheus UI and on the dashboard only. Project 03 has the Alertmanager setup; point this Prometheus at it to get notifications.

## Design choices

- **File-based discovery with labels.** `zone` and `role` are set where the host is declared, so every dashboard and alert can filter on them. A plain `static_configs` list does not scale past a few dozen machines.
- **A `host` label without the port.** Tables read better and Linux and Windows rows line up.
- **Zone-level alert.** When more than 30% of a zone is down the cause is usually network or power, and one alert is more useful than forty.
- **Clock drift as a first-class signal.** I have seen database nodes drift many minutes apart in production. Drift makes logs impossible to correlate and can break replication and TLS, and nobody notices until an incident. The rules compare each host clock with the scrape timestamp.
- **Read-only filesystem alert.** A disk error remounts ext4 read-only; services keep answering health checks while silently failing to write.
- **Exporter ports closed to everyone but Prometheus** on Windows. On Linux, do the same with the host firewall or security group.

## Lessons from running exporters in production

- An exporter can become the problem: I have seen a database exporter with expensive collectors slow down a busy cluster. Check which collectors are on and what scrape interval they can afford.
- Pin exporter versions across the fleet. Metric names change between windows_exporter releases, and mixed versions break dashboards for some hosts only.
- Keep the offline install path working. Many servers cannot reach GitHub.

## Results to record

- Hosts monitored: [N] Linux, [N] Windows
- Time from stopping a host's exporter to `HostDown` firing: [X] min
- Time to add a new host to monitoring, end to end: [X] min

## Not verified yet

`promtool check config` passes for the config and all 9 rules (Prometheus 3.1), YAML and JSON parse, and the bash script passes `bash -n`. The stack has not been started from this repository and the exporter scripts have not been run. Do both, and check the metric names against the windows_exporter version you install (`windows_time_current_timestamp_seconds` and `windows_logical_disk_size_bytes` differ in some releases), and whether the MSI adds its own firewall rule open to all addresses, before quoting this project.
