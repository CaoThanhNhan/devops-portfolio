# Runbook: HighMemoryUsage / HighCpuUsage

**Impact:** none yet. These are warnings: the host is close to its limits and the service may slow down or be killed.

1. What is using the resource? `top` (press `M` for memory, `P` for CPU), or per container: `docker stats --no-stream`.
2. Is it one process growing over time (a leak) or load from traffic? Compare with the request-rate panel on the dashboard.
3. Has the kernel already killed something? `dmesg -T | grep -i -E "oom|killed process"`
4. Is the host swapping? `vmstat 1 5`, columns `si` and `so` should be 0.

## Actions

| Finding | Action |
|---|---|
| One container keeps growing | Restart it to recover, set a memory limit, open a ticket for the leak |
| Traffic is genuinely higher | Add replicas or a larger instance |
| A batch job (backup, report) causes the spike | Move it to a quiet hour or limit it with `nice` and `ionice` |

If the warning repeats weekly without action, either fix the cause or change the threshold. A warning nobody acts on should not exist.
