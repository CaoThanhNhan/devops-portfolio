# Runbook: HighErrorRate / HighLatencyP95

**Impact:** some requests fail or are slow.

1. Open the Grafana dashboard "Deploy Log: RED and host overview". Which status codes rose, and when?
2. Compare the start time with the latest deployment. A match means roll back.
3. Check the database: connections, slow queries, locks.
   `SELECT pid, state, wait_event_type, now() - query_start AS runtime, query FROM pg_stat_activity WHERE state <> 'idle' ORDER BY runtime DESC;`
4. Check host saturation on the same dashboard: CPU, memory, disk.
5. Read application logs for the failing path: `docker compose logs --since=15m app | grep ' 5[0-9][0-9] '`.

If no cause is found within 15 minutes and users are affected, roll back to the last known good version and continue the investigation without the pressure.
