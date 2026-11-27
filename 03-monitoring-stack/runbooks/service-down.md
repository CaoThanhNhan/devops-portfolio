# Runbook: ServiceDown / ReadinessProbeFailing

**Impact:** users cannot record or list deployments.

## Triage (first 5 minutes)

1. Is the container running? `docker compose ps app` (Kubernetes: `kubectl -n deploylog get pods`)
2. Why did it stop? `docker compose logs --tail=100 app` (Kubernetes: `kubectl -n deploylog describe pod <pod>` and `kubectl logs <pod> --previous`)
3. Does liveness pass while readiness fails? `curl -i localhost:8000/healthz` then `curl -i localhost:8000/readyz`. If only readiness fails, the database is the problem, not the app.
4. Did a deployment just happen? Check the latest pipeline run. If yes, roll back first and investigate after: `kubectl -n deploylog rollout undo deployment/deploylog`.

## Common causes

| Symptom | Cause | Fix |
|---|---|---|
| `CrashLoopBackOff`, exit code 137 | Out of memory | Raise the memory limit, look for a leak |
| `ImagePullBackOff` | Wrong tag or private registry | Fix the tag or the pull secret |
| `/readyz` returns 503 `OperationalError` | Database down or wrong credentials | Check the database pod or RDS status and the secret |
| Container healthy, scrape fails | Network or wrong target | `docker compose exec prometheus wget -qO- app:8000/metrics` |

## After the incident

Write down the timeline, the cause, and one change that would have detected or prevented it sooner.
