#!/usr/bin/env bash
# Prove that the latest backup can be restored: restore it into a scratch database,
# count the tables, then drop the scratch database.
#
# Usage: pg_restore_test.sh <database>
set -euo pipefail

log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

[[ $# -eq 1 ]] || die "usage: $0 <database>"
DB="$1"
[[ "$DB" =~ ^[A-Za-z0-9_-]+$ ]] || die "invalid database name: $DB"
BACKUP_DIR="${BACKUP_DIR:-/var/backups/postgres}"

LATEST="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name "${DB}_*.dump" | sort | tail -n 1)"
[[ -n "$LATEST" ]] || die "no backup found for $DB in $BACKUP_DIR"

if [[ -f "$LATEST.sha256" ]]; then
  sha256sum --check --quiet "$LATEST.sha256" || die "checksum mismatch for $LATEST"
fi

SCRATCH="restore_test_$(date -u +%Y%m%d%H%M%S)_$$"
cleanup() { dropdb --if-exists "$SCRATCH" >/dev/null 2>&1 || true; }
trap cleanup EXIT

log "restoring $LATEST into $SCRATCH"
START=$(date +%s)
createdb "$SCRATCH"
pg_restore --no-owner --exit-on-error --dbname="$SCRATCH" "$LATEST"
TABLES="$(psql --no-psqlrc -At -d "$SCRATCH" -c \
  "SELECT count(*) FROM information_schema.tables WHERE table_schema NOT IN ('pg_catalog','information_schema')")"
ELAPSED=$(( $(date +%s) - START ))

[[ "$TABLES" -gt 0 ]] || die "restore produced no tables"
log "restore OK: $TABLES tables in ${ELAPSED}s (this is your measured recovery time)"
