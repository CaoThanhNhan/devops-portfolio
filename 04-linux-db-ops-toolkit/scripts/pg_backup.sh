#!/usr/bin/env bash
# Back up one PostgreSQL database, verify the archive, and prune old backups.
#
# Usage: pg_backup.sh <database>
# Environment:
#   BACKUP_DIR       where backups are stored        (default /var/backups/postgres)
#   RETENTION_DAYS   delete local backups older than (default 7)
#   S3_BUCKET        optional, e.g. s3://my-bucket/pg (requires the aws CLI)
#   PGHOST PGPORT PGUSER and ~/.pgpass are used by pg_dump as usual.
set -euo pipefail

log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

[[ $# -eq 1 ]] || die "usage: $0 <database>"
DB="$1"
[[ "$DB" =~ ^[A-Za-z0-9_-]+$ ]] || die "invalid database name: $DB"

BACKUP_DIR="${BACKUP_DIR:-/var/backups/postgres}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"
[[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] || die "RETENTION_DAYS must be a number"

command -v pg_dump >/dev/null || die "pg_dump not found"
command -v pg_restore >/dev/null || die "pg_restore not found"

umask 077   # backups contain all the data: readable by the owner only
mkdir -p "$BACKUP_DIR"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FINAL="$BACKUP_DIR/${DB}_${STAMP}.dump"
TMP="$FINAL.partial"

# A failed run must not leave a half-written file that looks like a backup.
trap 'rm -f "$TMP"' EXIT

log "dumping $DB"
pg_dump --format=custom --no-owner --file="$TMP" "$DB"

log "verifying archive"
pg_restore --list "$TMP" >/dev/null || die "archive is not readable"
[[ -s "$TMP" ]] || die "archive is empty"

mv "$TMP" "$FINAL"
sha256sum "$FINAL" > "$FINAL.sha256"
log "backup written: $FINAL ($(du -h "$FINAL" | cut -f1))"

if [[ -n "${S3_BUCKET:-}" ]]; then
  command -v aws >/dev/null || die "S3_BUCKET is set but the aws CLI is missing"
  aws s3 cp --only-show-errors "$FINAL" "$S3_BUCKET/"
  aws s3 cp --only-show-errors "$FINAL.sha256" "$S3_BUCKET/"
  log "uploaded to $S3_BUCKET"
fi

# Prune only this database's files, and only after the new backup succeeded.
find "$BACKUP_DIR" -maxdepth 1 -type f \
  \( -name "${DB}_*.dump" -o -name "${DB}_*.dump.sha256" \) \
  -mtime +"$RETENTION_DAYS" -print -delete | while read -r f; do log "pruned $f"; done

log "done"
