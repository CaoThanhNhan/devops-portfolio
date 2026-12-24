# What broke, and what changed

Notes on the failures found while building this repository, newest last. Each entry says what I saw, what the cause was and what is different now. All of them were found by a workflow run or by looking at its output, on 27 November 2026.

## 1. The page would not publish

**Seen:** the `pages` workflow built the site and then failed at the deploy step with `No artifacts named "github-pages" were found`.

**Cause:** the upload action and the deploy action were on versions that do not agree on how the artifact is stored.

**Changed:** `upload-pages-artifact` moved to v4, matching `deploy-pages` v4. Commit `2ed9842`.

**Kept in mind:** pin the pair of actions together. Updating only one of them breaks the hand-over between two steps that each pass on their own.

## 2. shellcheck on scripts that already worked

**Seen:** the first workflow run failed on two findings: an unused loop variable in `05-swarm-stack-deploy/deploy.sh` (SC2034) and a sourced env file in `08-keycloak-sso/scripts/bootstrap.sh` that shellcheck could not follow (SC1091).

**Changed:** the loop variable is `_`, and the sourcing line carries a directive that says the file is not followed on purpose. The first attempt put the directive on the wrong line and failed again; it has to sit directly above the line it applies to. Commits `8f27bc5`, `f3e6db3`.

## 3. A backup that succeeded and could not be restored

**Seen:** in `04-linux-db-ops-toolkit`, the backup step was green and the restore test failed:

```
pg_restore: error: could not execute query: ERROR:  unrecognized configuration parameter "transaction_timeout"
```

**Cause:** the runner's `pg_dump` came from a newer major version than the PostgreSQL 16 server. The newer client writes `SET transaction_timeout = 0;` into the archive, and a version 16 server does not know that setting.

**Changed:** the workflow runs the scripts with client tools of the server's major version. Commit `8f27bc5`.

**Kept in mind:** a backup job that exits 0 says nothing about whether the backup restores. This is the reason the restore test exists, and it paid for itself on its first run.

## 4. "No data" on the error panel

**Seen:** the first dashboard screenshot taken by CI for `03-monitoring-stack` showed the error ratio panel as "No data", and the deployments counter in red.

**Cause:** with no 5xx responses the numerator of the ratio is an empty result, so the whole expression is empty. The counter was red because the default threshold colours any value above 80 as bad.

**Changed:** the query ends with `or vector(0)`, and the counter has a fixed colour. Commit `4a24a86`.

**Kept in mind:** I had read the dashboard JSON and it looked right. The fault only showed in a picture of the running dashboard, which is why the workflow takes one.

## 5. Manual rollback slower than automatic rollback

**Seen:** in `05-swarm-stack-deploy`, Swarm rolled a failing update back by itself in 30 s, while `./deploy.sh rollback` took about 70 s to converge.

**Cause:** the rollback configuration stops a task before it starts the replacement, one task at a time, and waits for each health check.

**Changed:** nothing yet. It is recorded in the project's "Measured" table. A start-first rollback order would be faster, and I have not tested what it does to the database connections during the switch.

## 6. Two manual runs racing to push a screenshot

**Seen:** on 24 December 2026 all eight workflows were started by hand at the same moment. `06-fleet-monitoring` passed every check and then failed at its last step with `! [rejected] main -> main (fetch first)`.

**Cause:** the workflows of projects 03 and 06 both commit a fresh dashboard screenshot on a manual run. Project 03 pushed first, so the checkout in the other job was one commit behind.

**Changed:** the step now rebases on `main` before it pushes, and tries up to three times.
