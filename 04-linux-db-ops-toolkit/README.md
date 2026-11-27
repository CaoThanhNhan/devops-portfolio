# Linux and database operations toolkit

[![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/04-linux-db-ops-toolkit.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/04-linux-db-ops-toolkit.yml)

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

## What CI checks on every push

1. `shellcheck` passes on all four scripts.
2. A database with 1,000 rows is created on a PostgreSQL 16 service container and backed up with `pg_backup.sh`.
3. `pg_restore_test.sh` verifies the checksum, restores the dump into a scratch database and counts the tables.
4. No `restore_test_*` database is left behind afterwards.
5. A few bytes are appended to the dump. The next restore test must refuse it because the checksum no longer matches.
6. `healthcheck.sh` runs on the runner.

## What the first CI run taught me

The restore failed the first time it ran in CI:

```
pg_restore: error: could not execute query: ERROR:  unrecognized configuration parameter "transaction_timeout"
```

The runner's `pg_dump` was from a newer major version than the PostgreSQL 16 server. A newer `pg_dump` writes `SET transaction_timeout = 0;` at the top of the archive, and a version 16 server does not know that setting. The backup step had reported success, so only the restore test showed the problem. The fix in CI is to run the scripts with client tools from the same major version as the server. On a real host the rule is the same: install the client package that matches the server, and do not trust a backup until it has been restored.

## Not verified

- The S3 upload path in `pg_backup.sh`.
- The four systemd units. They have never been installed on a host.
- Backup size and restore time for a database of realistic size. The CI database is 1,000 rows and restores in under a second, which says nothing about a 50 GB one.
