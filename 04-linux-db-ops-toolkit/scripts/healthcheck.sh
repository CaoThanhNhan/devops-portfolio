#!/usr/bin/env bash
# Host health check. Prints one line per check and exits 1 if any check fails,
# so it works from cron, a systemd timer or a CI job.
#
# Usage: healthcheck.sh [-u URL]... [-s systemd-unit]... [-d max-disk-percent] [-m min-free-memory-percent]
set -uo pipefail

URLS=(); UNITS=(); DISK_MAX=85; MEM_MIN=10; FAILED=0

usage() { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
while getopts ":u:s:d:m:h" opt; do
  case "$opt" in
    u) URLS+=("$OPTARG") ;;
    s) UNITS+=("$OPTARG") ;;
    d) DISK_MAX="$OPTARG" ;;
    m) MEM_MIN="$OPTARG" ;;
    *) usage ;;
  esac
done
[[ "$DISK_MAX" =~ ^[0-9]+$ && "$MEM_MIN" =~ ^[0-9]+$ ]] || usage

ok()   { printf 'OK    %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; FAILED=1; }

# Disk: every real filesystem must be below the threshold.
while read -r pct mount; do
  used="${pct%\%}"
  if (( used >= DISK_MAX )); then fail "disk $mount at ${used}% (limit ${DISK_MAX}%)"
  else ok "disk $mount at ${used}%"; fi
done < <(df -P -x tmpfs -x devtmpfs -x overlay -x squashfs | awk 'NR>1 {print $5, $6}')

# Memory: MemAvailable is the kernel's own estimate of memory usable without swapping.
if [[ -r /proc/meminfo ]]; then
  total=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
  avail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
  free_pct=$(( avail * 100 / total ))
  if (( free_pct < MEM_MIN )); then fail "memory ${free_pct}% available (minimum ${MEM_MIN}%)"
  else ok "memory ${free_pct}% available"; fi
fi

# Load: compare the 5-minute load average with the number of CPUs.
cpus=$(nproc)
load5=$(awk '{print $2}' /proc/loadavg)
if awk -v l="$load5" -v c="$cpus" 'BEGIN {exit !(l > c * 2)}'; then
  fail "load average $load5 on $cpus CPUs"
else ok "load average $load5 on $cpus CPUs"; fi

for unit in "${UNITS[@]}"; do
  if systemctl is-active --quiet "$unit"; then ok "service $unit active"
  else fail "service $unit is $(systemctl is-active "$unit" 2>/dev/null || true)"; fi
done

for url in "${URLS[@]}"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$url" || true)
  if [[ "$code" =~ ^2 ]]; then ok "http $url -> $code"
  elif [[ "$code" == "000" || -z "$code" ]]; then fail "http $url -> no response"
  else fail "http $url -> $code"; fi
done

exit "$FAILED"
