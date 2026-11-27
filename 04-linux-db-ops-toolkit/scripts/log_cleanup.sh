#!/usr/bin/env bash
# Compress logs older than N days and delete compressed logs older than M days.
# Dry run by default: nothing changes until --apply is given.
#
# Usage: log_cleanup.sh <directory> [--compress-after DAYS] [--delete-after DAYS] [--apply]
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }

[[ $# -ge 1 ]] || die "usage: $0 <directory> [--compress-after DAYS] [--delete-after DAYS] [--apply]"
DIR="$1"; shift
COMPRESS_AFTER=3; DELETE_AFTER=30; APPLY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --compress-after) COMPRESS_AFTER="${2:?}"; shift 2 ;;
    --delete-after)   DELETE_AFTER="${2:?}"; shift 2 ;;
    --apply)          APPLY=1; shift ;;
    *) die "unknown option: $1" ;;
  esac
done
[[ "$COMPRESS_AFTER" =~ ^[0-9]+$ && "$DELETE_AFTER" =~ ^[0-9]+$ ]] || die "days must be numbers"
[[ -d "$DIR" ]] || die "not a directory: $DIR"

# Refuse system paths: a typo must not clean / or /etc.
REAL="$(realpath "$DIR")"
case "$REAL" in
  /|/etc|/etc/*|/usr|/usr/*|/bin|/sbin|/lib|/lib/*|/lib64|/boot|/boot/*|/home|/root|/opt|\
  /var|/var/log|/var/lib|/var/lib/*|/proc|/proc/*|/sys|/sys/*|/dev|/dev/*|/run|/run/*)
    die "refusing to clean $REAL (give an application log directory such as /var/log/myapp)" ;;
esac

(( APPLY )) || echo "DRY RUN (add --apply to make changes)"

while IFS= read -r -d '' f; do
  echo "compress $f"
  (( APPLY )) && gzip -- "$f"
done < <(find "$REAL" -type f -name '*.log' -mtime +"$COMPRESS_AFTER" -print0)

while IFS= read -r -d '' f; do
  echo "delete   $f"
  (( APPLY )) && rm -f -- "$f"
done < <(find "$REAL" -type f -name '*.log.gz' -mtime +"$DELETE_AFTER" -print0)

exit 0
