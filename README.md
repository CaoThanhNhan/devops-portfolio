# DevOps portfolio

Site: https://caothanhnhan.github.io/devops-portfolio/

I am Cao Thanh Nhan, a DevOps engineer in Ho Chi Minh City. At work I operate on-premises platforms of a few hundred Ubuntu and Windows Server machines. Those systems are private, so this repository rebuilds the patterns I use there, plus a few I am learning, in a form anyone can read and run.

## The projects

| Folder | What it is | What its workflow proves | Status |
|---|---|---|---|
| [`01-cicd-k8s-webapp`](01-cicd-k8s-webapp) | Flask and PostgreSQL service with its delivery path to Kubernetes | Tests, image, release to a kind cluster, then a broken release that must roll back | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/01-cicd-k8s-webapp.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/01-cicd-k8s-webapp.yml) |
| [`02-terraform-aws-infra`](02-terraform-aws-infra) | VPC, EC2 and private RDS on AWS | `validate` and six tests against a mocked provider. Never applied | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/02-terraform-aws-infra.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/02-terraform-aws-infra.yml) |
| [`03-monitoring-stack`](03-monitoring-stack) | Prometheus, Alertmanager, Grafana, 8 alert rules, 4 runbooks | Stack starts, all targets up, and an alert fired on purpose reaches Alertmanager | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/03-monitoring-stack.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/03-monitoring-stack.yml) |
| [`04-linux-db-ops-toolkit`](04-linux-db-ops-toolkit) | Bash scripts for PostgreSQL backup, restore testing, health checks | Backup, restore into a scratch database, tampered backup refused | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/04-linux-db-ops-toolkit.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/04-linux-db-ops-toolkit.yml) |
| [`05-swarm-stack-deploy`](05-swarm-stack-deploy) | Three-service Docker Swarm stack with one deploy script | Rolling update with zero failed requests, automatic rollback, offline deploy | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/05-swarm-stack-deploy.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/05-swarm-stack-deploy.yml) |
| [`06-fleet-monitoring`](06-fleet-monitoring) | Prometheus for a fleet of Linux and Windows hosts, 9 alert rules | Unit tests for the alert rules, a host added without a restart | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/06-fleet-monitoring.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/06-fleet-monitoring.yml) |
| [`07-jenkins-pipeline-as-code`](07-jenkins-pipeline-as-code) | Jenkins built from files, with a declarative pipeline | Jenkins starts from code; the deploy script rolls back a bad release | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/07-jenkins-pipeline-as-code.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/07-jenkins-pipeline-as-code.yml) |
| [`08-keycloak-sso`](08-keycloak-sso) | Keycloak single sign-on for Grafana with role mapping | Realm import, setup script, login redirect with PKCE, role in the token | [![CI](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/08-keycloak-sso.yml/badge.svg)](https://github.com/CaoThanhNhan/devops-portfolio/actions/workflows/08-keycloak-sso.yml) |

Projects 01 to 04 follow one small service, Deploy Log, from a commit to a cluster, with the infrastructure, monitoring and backups around it. 05 and 06 are generic rebuilds of things I do at work: Docker Swarm deployments and fleet monitoring. 07 and 08 are labs for tools I do not use at work yet.

## How to read the badges

Each project has a workflow in [`.github/workflows`](.github/workflows) that runs when that project changes. The workflows do more than lint. They start the stack on the GitHub runner and check what the README says it does: Prometheus targets must be up, a backup must restore, a rolling update must not drop a request, a broken Kubernetes release must roll back.

Every project README ends with two sections, "What CI checks on every push" and "Not verified". The second one is the list of things I have not proven yet. Project 02 has the longest one.

## Measured

Figures printed by workflow steps. Each is from one run on a GitHub-hosted runner with a single node, so they describe what happened in that run and are not benchmarks.

| Value | What | Project |
|---|---|---|
| 88 s | Stopping the service until `ServiceDown` fires (`for: 1m`, 15 s scrape). Clears 30 s after a restart | [03](03-monitoring-stack#measured) |
| 0 | Failed requests during a rolling update of two replicas, one probe every 0.5 s | [05](05-swarm-stack-deploy#measured) |
| 30 s | Failing health check until Swarm finished rolling back by itself | [05](05-swarm-stack-deploy#measured) |
| about 70 s | Manual, stop-first rollback of the same service | [05](05-swarm-stack-deploy#measured) |
| 34 s | Deploy script detecting a bad image and restoring the previous one | [07](07-jenkins-pipeline-as-code) |
| 223 MB | Application image. Large for what it does | [01](01-cicd-k8s-webapp#measured) |
| 344 MB | Offline archive of the whole Swarm stack | [05](05-swarm-stack-deploy#measured) |

## What broke

[`NOTES.md`](NOTES.md) is the list of things that failed while I built this, what the cause was and what changed. The checks in the workflows mostly exist because of that list.

## Layout

All eight projects share this repository so they can be read in one place. GitHub only runs workflows from the repository root, so the workflow files inside project folders (for example `01-cicd-k8s-webapp/.github/workflows/ci.yml`) are kept as the pipeline each project would have in its own repository. They do not run here.

The `website` folder is the page linked above: one HTML file, published by the `pages` workflow.

## Contact

caothanhnhan.1107@gmail.com
