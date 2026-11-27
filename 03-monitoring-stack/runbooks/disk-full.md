# Runbook: DiskAlmostFull / DiskWillFillIn24Hours

**Impact:** when a disk fills, databases stop accepting writes and containers fail to start.

1. Which filesystem? `df -h` and, for inodes, `df -i`.
2. What is using it? `sudo du -xh / --max-depth=2 2>/dev/null | sort -h | tail -20`
3. Usual suspects:
   - Docker: `docker system df`, then `docker image prune -a --filter "until=168h"` and `docker builder prune`.
   - Logs: `journalctl --disk-usage`, then `sudo journalctl --vacuum-time=7d`.
   - Container logs without rotation: `sudo sh -c 'du -sh /var/lib/docker/containers/*/*-json.log' | sort -h | tail`.
   - Deleted files still held open: `sudo lsof +L1`. Restart the process that holds them.
4. Never delete database files by hand. Free space elsewhere or extend the volume.

**Prevention:** log rotation for Docker (`max-size`, `max-file` in `/etc/docker/daemon.json`), a scheduled image prune, and the 24-hour prediction alert in this project.
