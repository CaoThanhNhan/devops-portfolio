# Linux and database operations toolkit

Bash scripts for the routine jobs that keep a small server and its PostgreSQL database healthy: backups that are verified, restores that are tested, health checks and log cleanup. It builds on my background as a database developer, where data migration and integrity checks were daily work.

## What it shows

| Script | Purpose | Safety features |
|---|---|---|
| `scripts/pg_backup.sh` | Dump a database, verify the archive, write a checksum, optionally upload to S3, prune old backups | Writes to a `.partial` file first, prunes only after success, validates the database name |
| `scripts/pg_restore_test.sh` | Restore the latest backup into a scratch database and report how long it took | Verifies the checksum, always drops the scratch database, fails if no tables are restored |
| `scripts/healthcheck.sh` | Check disk, memory, load, systemd units and HTTP endpoints | Exit code 1 on any failure, so cron, systemd or CI can react |
| `scripts/log_cleanup.sh` | Compress old logs and delete very old ones | Dry run by default, refuses system directories such as `/etc`, `/var/log` itself and `/var/lib` |
| `systemd/pg-backup.*` | Nightly backup with a systemd timer | Runs as `postgres`, read-only filesystem except the backup directory |
| `systemd/pg-restore-test.*` | Weekly restore test with a systemd timer | Runs as `postgres`, read-only filesystem |

## Usage

```bash
chmod +x scripts/*.sh                          # once; on Windows also: git update-index --chmod=+x scripts/*.sh

# Backup, keeping 7 days locally
BACKUP_DIR=/var/backups/postgres RETENTION_DAYS=7 ./scripts/pg_backup.sh deploylog

# Prove the backup restores, and measure the recovery time
BACKUP_DIR=/var/backups/postgres ./scripts/pg_restore_test.sh deploylog

# Health check: disk limit 85%, two services, one endpoint
./scripts/healthcheck.sh -d 85 -s docker -s postgresql -u http://localhost:8000/readyz

# Log cleanup: preview first, then apply
./scripts/log_cleanup.sh /var/log/myapp --compress-after 3 --delete-after 30
./scripts/log_cleanup.sh /var/log/myapp --compress-after 3 --delete-after 30 --apply
```

## Install the nightly backup and the weekly restore test

```bash
sudo mkdir -p /opt/ops-toolkit && sudo cp -r scripts /opt/ops-toolkit/
sudo install -d -o postgres /var/backups/postgres
sudo chmod +x /opt/ops-toolkit/scripts/*.sh
sudo cp systemd/pg-*.service systemd/pg-*.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now pg-backup.timer pg-restore-test.timer
systemctl list-timers 'pg-*'
```

## Design decisions

- **A backup that has never been restored is a hope, not a backup.** The restore test is a separate script so it can run on a schedule.
- **`set -euo pipefail` and traps.** A failed dump never leaves a file that looks like a good backup.
- **Dry run by default** for anything that deletes.
- **systemd timer instead of cron.** `Persistent=true` runs a missed job after downtime, and output goes to the journal (`journalctl -u pg-backup`).

## Results to record

- Backup size and duration for a database of [X] GB: [Y] MB in [Z] seconds
- Measured restore time: [X] seconds
- Number of restore tests run: [N]

## Verification status

All four scripts were executed. Backup, pruning, checksum and restore test were run against a temporary PostgreSQL 16 instance, including the failure case of a missing database. The S3 upload path and the four systemd units have not been run yet.
