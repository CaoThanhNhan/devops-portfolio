# 07. Jenkins pipeline as code

A Jenkins server that is built from files: plugins, users, credentials and the pipeline job are all declared in this repository. `docker compose up` gives a working Jenkins with one job that tests, builds, scans, publishes and deploys a small service, and rolls the deployment back if the new version does not become ready.

It is the Jenkins counterpart of project 01, which does the same job with GitHub Actions. Many on-premises teams run Jenkins, so I wanted the same pipeline in both.

## What it shows

| Area | Implementation |
|---|---|
| Jenkins as code | Custom image with pinned plugin list (`jenkins/plugins.txt`), no setup wizard, configuration from `jenkins/casc.yaml` (Configuration as Code), job created by Job DSL |
| Pipeline | Declarative `Jenkinsfile`: lint and unit tests, image build, smoke test, vulnerability scan, push, deploy |
| Test reporting | Tests run inside a build stage of the image; the JUnit report is copied out and published in Jenkins |
| Security gate | Trivy fails the build on HIGH or CRITICAL findings that have a fix |
| Secrets | Registry login stored as a Jenkins credential, injected with `withCredentials`, read by the shell so it never appears in the log |
| Deployment | `scripts/deploy.sh` replaces the staging container, waits for `/readyz`, and returns to the previous image on failure |
| Housekeeping | Build timeout, no concurrent builds, old builds discarded, workspace cleaned |

## Architecture

```
git push --> Jenkins (polls every 5 minutes)
               |
               |  Jenkinsfile
               |-- docker build --target test  -> ruff + pytest -> JUnit report
               |-- docker build --target runtime
               |-- smoke test   (start container, wait for /readyz)
               |-- Trivy scan   (HIGH, CRITICAL)
               |-- docker push  -> registry (localhost:5000)        main only
               '-- deploy.sh    -> staging container on :8090        main only
                                   '-- not ready in 30 s -> previous image again
```

Jenkins runs in a container and drives the host's Docker daemon through the mounted socket. The pipeline uses only the Docker CLI, so Jenkins needs no Python, Node or other toolchain.

## Run it

Needs Docker Engine on Linux or WSL2.

```bash
# 1. Push this project to a Git repository that Jenkins can read (public, branch "main").
# 2. Configure
cp .env.example .env
#    set JENKINS_ADMIN_PASSWORD, PIPELINE_REPO_URL and DOCKER_GID:
getent group docker | cut -d: -f3

# 3. Start
docker compose up -d --build
```

Open http://localhost:8080, sign in with the admin user from `.env`, open the job **deploylog** and press **Build Now**. After a green run:

```bash
curl -s localhost:8090/readyz                 # the staging container
curl -s localhost:5000/v2/deploylog/tags/list # the image in the local registry
```

## Drills

| Drill | How | Expected result |
|---|---|---|
| Failing test | Break an assertion in `app/tests/test_app.py`, push | Build stops at the first stage, the test report shows the failure, staging is untouched |
| Failed deployment | In `Dockerfile`, change the last `CMD` to `["sleep", "3600"]`, push | Tests and build pass, the smoke test fails, nothing is pushed or deployed |
| Rollback | Run `STAGING_PORT=8090 sh scripts/deploy.sh busybox:latest` by hand on the host | The script reports that the release did not become ready, then starts the previous image again |
| Rebuild the server | `docker compose down -v && docker compose up -d --build` | Jenkins comes back with the same user, credential and job, because nothing was configured by hand |

## Design decisions

- **Configuration as Code instead of clicking.** A Jenkins set up by hand cannot be reviewed or rebuilt. Here a change to the server is a pull request.
- **Tests run in an image stage.** The build agent stays generic, and the tests run against exactly the dependencies that ship.
- **Rollback reads the running container.** The previous image is taken from `docker inspect`, so the script returns to what was really serving.
- **`disableConcurrentBuilds`.** Two deployments at once would race on the same container.
- **Secrets in single-quoted `sh` steps.** Groovy string interpolation of a secret prints it into the build log. Letting the shell read the variable avoids that.

## Security notes

- Mounting `/var/run/docker.sock` gives the Jenkins container root-equivalent control of the host. That is fine on a practice machine. On a shared server, use separate build agents, rootless Docker or a remote builder.
- The admin password comes from `.env`, which is ignored by Git. In a real setup it would come from a secret store, and login would go through SSO (see project 08).
- Jenkins and the registry listen on `127.0.0.1` only.
- The plugin list has no versions pinned yet. After the first successful build, record the installed versions (`Manage Jenkins > Plugins`) in `plugins.txt` as `name:version`.

## Results to record

- Time for a full pipeline run, first and second run: [X] min, [Y] min
- Time from `docker compose up` to a usable Jenkins: [X] min
- Time for the rollback drill to restore the previous release: [X] seconds

## Verification status

Checked: the 9 unit tests and lint pass; `docker compose config` accepts the compose file; `casc.yaml` parses; both shell scripts pass a syntax check; the deploy and rollback logic of `deploy.sh` was exercised with a stand-in for the `docker` command (first deploy, failed deploy with rollback, failed first deploy).

Not yet run: building the Jenkins image, starting Jenkins, loading `casc.yaml`, and executing the `Jenkinsfile`. Expect to fix small things on the first real run, for example a plugin that the configuration needs but the list lacks.
