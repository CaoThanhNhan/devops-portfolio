# DevOps Portfolio

Live site: https://caothanhnhan.github.io/devops-portfolio/

Eight hands-on DevOps projects by Cao Thanh Nhan. Each folder is self-contained and has its own README with how to run it and what it demonstrates.

| Folder | What it contains | Skills |
|---|---|---|
| [`01-cicd-k8s-webapp`](01-cicd-k8s-webapp) | Flask and PostgreSQL app, Dockerfile, GitHub Actions pipeline, Kubernetes manifests | Docker, Kubernetes, CI/CD |
| [`02-terraform-aws-infra`](02-terraform-aws-infra) | VPC, EC2 and RDS on AWS with Terraform | Cloud, infrastructure as code |
| [`03-monitoring-stack`](03-monitoring-stack) | Prometheus, Grafana, Alertmanager, alert rules, runbooks | Monitoring, incident response |
| [`04-linux-db-ops-toolkit`](04-linux-db-ops-toolkit) | Bash scripts for PostgreSQL backup, restore testing and host health checks | Linux, Bash, database operations |
| [`05-swarm-stack-deploy`](05-swarm-stack-deploy) | Three-service Docker Swarm stack with a one-command deploy script | Docker Swarm, on-premises deployment |
| [`06-fleet-monitoring`](06-fleet-monitoring) | File-based Prometheus targets, alert rules, fleet dashboard, exporter installers for Ubuntu and Windows | Fleet monitoring, PowerShell |
| [`07-jenkins-pipeline-as-code`](07-jenkins-pipeline-as-code) | Jenkins configured from code, Jenkinsfile with test, scan, push and deploy with rollback | Jenkins, pipeline as code |
| [`08-keycloak-sso`](08-keycloak-sso) | Keycloak single sign-on for Grafana over OpenID Connect with role mapping | Keycloak, SSO |
| [`website`](website) | The single-page portfolio site published with GitHub Pages | |

The projects live together in this one repository, so the workflow files inside each project folder are examples and do not run here. Only the `pages` workflow at the repository root runs, and it publishes the `website` folder.
