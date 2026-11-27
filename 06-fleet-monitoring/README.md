# 06. Fleet monitoring for mixed Linux and Windows hosts

[![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/06-fleet-monitoring.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/06-fleet-monitoring.yml)

Prometheus and Grafana for a fleet of servers rather than one application: who is up, who is down, which disks are filling, and whose clock is wrong. Hosts are grouped by network zone and role.

This is a generic rebuild of the kind of monitoring I work with on on-premises platforms with Ubuntu and Windows Server machines. Nothing here comes from an employer or client: host names are examples and the dashboard was written for this repository.

Project 03 answers "is my service healthy?". This project answers "is my fleet healthy?".

![Fleet summary dashboard](docs/dashboard.png)

*Taken by the CI job with headless Chrome, about two minutes after the stack started on a GitHub runner. It shows two hosts because the job adds a second target file while Prometheus is running. The Windows panels are empty because CI has no Windows host.*

## How a host gets into monitoring

```mermaid
flowchart LR
  f1["targets/linux-*.yml"] --> sd["file-based discovery"]
  f2["targets/windows-*.yml"] --> sd
  sd -->|"adds zone, role and host labels"| prom["Prometheus"]
  prom -->|":9100"| ne["node_exporter on Ubuntu hosts"]
  prom -->|":9182"| we["windows_exporter on Windows hosts"]
  prom --> rules["9 alert rules"]
  prom --> graf["Grafana fleet dashboard, filtered by zone"]
```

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

## What CI checks on every push

1. `promtool check config` accepts the configuration and all 9 alert rules (Prometheus 3.1).
2. `promtool test rules` runs [`prometheus/alerts_test.yml`](prometheus/alerts_test.yml), which feeds made-up series to the rules and checks which alerts come out:
   - one host of four down: `HostDown` after 3 minutes, and no zone alert at 25%
   - half of a zone down at once: one `ManyHostsDownInZone` for that zone, nothing for the other zone
   - a clock 100 seconds ahead: `LinuxClockDrift` after 5 minutes, while a clock in step stays quiet
   - an ext4 mount that turns read-only fires, a read-only tmpfs does not
   - a Windows drive at 90% for 15 minutes fires with the right drive letter
3. `shellcheck` passes on the Linux installer, and the PowerShell parser reports no errors in the Windows installer.
4. The stack starts, and the host declared in `targets/linux-zone-a.yml` reports `up == 1` with the labels `zone="a"`, `role="demo"` and `host="node-exporter"`. That last label proves the relabelling that strips the port.
5. A new target file for zone `b` is written while Prometheus is running. The host appears within the refresh interval with no restart or reload.
6. Grafana is healthy and has provisioned the fleet dashboard, which is then screenshotted with headless Chrome.

## Not verified

- Neither installer has been run from this repository. The Linux one is checked for syntax only; the Windows one only parses.
- The Windows rules are unit-tested with made-up series but have never had a real Windows host to evaluate against. Metric names differ between windows_exporter releases (`windows_time_current_timestamp_seconds` and `windows_logical_disk_size_bytes` are two I would check first).
- Whether the windows_exporter MSI adds its own firewall rule open to all addresses, next to the restricted one the script creates.
- `WindowsClockDrift`, `LinuxHighCpu`, `LinuxLowMemory` and `LinuxDiskAlmostFull` have no unit test yet.
