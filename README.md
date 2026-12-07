# AWS EKS CI/CD Pipeline Automation

End-to-end DevOps project: a Flask web app is containerized, stored in Amazon ECR and
deployed to Amazon EKS with Helm. The infrastructure is built with Terraform, and both
the application and the infrastructure are delivered automatically by GitHub Actions –
**with no AWS keys stored anywhere** (GitHub OIDC).

> Author: **Maxim Gonik**

![The application running on EKS behind an AWS ALB](docs/screenshots/07-app-in-browser.png)

| Requirement | Status | Where |
|---|---|---|
| Terraform: S3 state, VPC (public + private), EKS, node group, ECR, IAM, outputs | ✅ | [`terraform/`](terraform/README.md) |
| Dockerfile + build & push to ECR | ✅ | [`app/`](app/README.md) |
| Helm chart, app reachable from the internet | ✅ | [`helm/`](helm/README.md) |
| GitHub Actions: build & push on `main`, deploy with Helm | ✅ | [`app-deploy.yml`](.github/workflows/app-deploy.yml) |
| **Bonus 1** – Terraform deployed by GitHub Actions | ✅ | [`terraform.yml`](.github/workflows/terraform.yml) |
| **Bonus 2** – Monitoring for the application | ✅ | [Monitoring](#bonus-2--monitoring) |

---

## Table of contents

1. [Architecture](#architecture)
2. [Tech stack](#tech-stack)
3. [Repository structure](#repository-structure)
4. [How it works](#how-it-works)
5. [Getting started](#getting-started)
6. [CI/CD pipelines](#cicd-pipelines)
7. [Security](#security)
8. [Cost](#cost)
9. [Design decisions](#design-decisions)
10. [Bonus 2 – Monitoring](#bonus-2--monitoring)
11. [Testing & evidence](#testing--evidence)
12. [Cleanup](#cleanup)
13. [Troubleshooting](#troubleshooting)
14. [Real problems solved during the run](#real-problems-solved-during-the-run)

---

## Architecture

```
                              ┌──────────────────────────┐
   git push ─────────────────►│      GitHub Actions      │
                              │  app-deploy  │ terraform │
                              └──────┬───────┴─────┬─────┘
                                     │  OIDC (temporary credentials, no keys)
   ┌─────────────────────────────────┼─────────────┼──────────────────────────┐
   │ AWS account                     ▼             ▼                          │
   │   ┌──────────┐   ┌──────────────────┐   ┌───────────┐   ┌────────────┐   │
   │   │   IAM    │   │ ECR (app images) │   │  EKS API  │   │ S3 (state) │   │
   │   └──────────┘   └────────┬─────────┘   └─────┬─────┘   └────────────┘   │
   │                           │ pull              │ manages                  │
   │  ┌────────────────────────┼───────────────────┼──────────────────────┐   │
   │  │ VPC 10.0.0.0/22        │                   │                      │   │
   │  │  ┌─────────────────────┼───────────────────┼───────────────────┐  │   │
   │  │  │ Public subnets (2 AZs)                  │                   │  │   │
   │  │  │      ┌─────────┐    │           ┌───────────────┐           │  │   │
   │  │  │      │   ALB   │    │           │  NAT gateway  │           │  │   │
   │  │  │      └────┬────┘    │           └───────▲───────┘           │  │   │
   │  │  └───────────┼─────────┼───────────────────┼───────────────────┘  │   │
   │  │  ┌───────────┼─────────┼───────────────────┼───────────────────┐  │   │
   │  │  │ Private subnets (2 AZs)        outbound only                │  │   │
   │  │  │   ┌───────▼─────────▼───────────────────┴────────────────┐  │  │   │
   │  │  │   │ Managed node group (t3.medium × 2)                   │  │  │   │
   │  │  │   │  app pods (HPA 2–4) · LB controller · metrics-server │  │  │   │
   │  │  │   │  Prometheus · Grafana · Alertmanager (monitoring)    │  │  │   │
   │  │  │   └──────────────────────────────────────────────────────┘  │  │   │
   │  │  └─────────────────────────────────────────────────────────────┘  │   │
   │  │                 S3 gateway endpoint (free – ECR layers skip NAT)  │   │
   │  └───────────────────────────────────────────────────────────────────┘   │
   └──────────────────────────────────────────────────────────────────────────┘
                                     ▲
   User ── http://<alb-dns-name> ────┘ (ALB → pod IPs directly, target-type ip)
```

**Request flow:** User → ALB (public subnets) → app pods (private subnets).
The pods and the nodes are **never** reachable from the internet; only the ALB is public.

**Deployment flow:** `git push` → GitHub Actions (OIDC) → build + scan → ECR → `helm upgrade` → EKS pulls the new image.

---

## Tech stack

| Area | Tools |
|---|---|
| Cloud | AWS – VPC, EKS 1.36, EC2 (AL2023), ECR, IAM, S3, KMS, CloudWatch, ALB |
| Infrastructure as Code | Terraform ≥ 1.10 (AWS provider 5.x), native S3 state locking |
| Containers | Docker multi-stage build, Python 3.12-slim, gunicorn |
| Application | Flask 3 + `prometheus-flask-exporter` |
| Kubernetes | Helm 3, AWS Load Balancer Controller 3.7, metrics-server 3.14, EKS Pod Identity |
| CI/CD | GitHub Actions, GitHub OIDC, Docker Buildx + GHA cache |
| Quality & security | hadolint, helm lint, tflint, checkov, Trivy |
| Monitoring (Bonus 2) | kube-prometheus-stack 94 – Prometheus, Grafana, Alertmanager, kube-state-metrics, node-exporter |

---

## Repository structure

```
.
├── .github/workflows/
│   ├── app-deploy.yml           # App CI/CD: test → build & push → deploy
│   └── terraform.yml            # Infra CI/CD (Bonus 1): validate → plan → approve → apply
├── app/                         # Flask app + multi-stage Dockerfile
│   ├── app.py                   #   /  /health  /metrics
│   ├── templates/index.html
│   ├── requirements.txt
│   └── Dockerfile
├── terraform/
│   ├── bootstrap/               # State bucket + GitHub OIDC + Terraform CI roles (run once)
│   ├── modules/
│   │   ├── vpc/                 # VPC, 4 subnets, IGW, NAT, routes, S3 endpoint
│   │   ├── eks/                 # Cluster, node group, add-ons, KMS, IAM, Pod Identity
│   │   ├── ecr/                 # Repository + lifecycle policy
│   │   └── github-oidc/         # Role for the app workflow (namespace-scoped)
│   ├── envs/dev/                # Wires the modules together with dev values
│   ├── .tflint.hcl
│   └── .checkov.yaml            # Accepted security trade-offs, each with a reason
├── helm/
│   ├── maxim-gonik-app/         # App chart: Deployment, Service, Ingress, HPA, PDB,
│   │   │                        #   ServiceMonitor, PrometheusRule, Grafana dashboard
│   │   └── dashboards/          # Grafana dashboard as code (JSON)
│   └── platform/                # Values for LB controller, metrics-server, kube-prometheus-stack
└── scripts/
    └── install-platform.sh      # Installs cluster add-ons, monitoring and the app namespace
```

---

## How it works

### 1. The application – [`app/`](app/README.md)
A small Flask app that shows **"Welcome to Maxim Gonik Project"**, plus the version,
environment and pod name (so you can see load balancing and new deployments).

| Endpoint | Used by |
|---|---|
| `/` | Users |
| `/health` | Kubernetes probes and the ALB health check |
| `/metrics` | Prometheus (Bonus 2) |

### 2. The container – multi-stage `Dockerfile`
- **builder** stage installs the dependencies into a virtualenv
- **runtime** stage copies only the venv + code → small, clean image
- non-root user (UID 10001), gunicorn instead of the Flask dev server, `HEALTHCHECK`

### 3. The infrastructure – [`terraform/`](terraform/README.md)

| Layer | What |
|---|---|
| State | S3 bucket: versioning, encryption, public access blocked, TLS only, native lock |
| Network | VPC `10.0.0.0/22` in 2 AZs: public `/26` ×2 (ALB, NAT), private `/24` ×2 (nodes, pods) |
| Cluster | EKS 1.36, secrets encrypted with KMS, Access Entries, audit log, standard support only |
| Nodes | One managed node group in the **private** subnets, IMDSv2, encrypted gp3, no SSH |
| Registry | ECR: immutable tags, scan on push, lifecycle policy |
| Identity | Pod Identity for the LB controller; GitHub OIDC roles for both workflows |

**Terraform outputs** (assignment minimum + extras):
`eks_cluster_name`, `eks_cluster_endpoint`, `ecr_repository_url`, `eks_cluster_role_arn`,
`eks_node_role_arn`, plus VPC/subnet IDs, role ARNs, account/region, and ready-to-run
`configure_kubectl` / `ecr_login_command`.

### 4. The deployment – [`helm/`](helm/README.md)
- **Deployment**: 2+ replicas spread across AZs, zero-downtime rolling update, probes,
  requests/limits, read-only root filesystem, Pod Security Standard *restricted*
- **Service** (ClusterIP) + **Ingress** → the AWS Load Balancer Controller creates an
  internet-facing **ALB**
- **HPA** 2–4 pods at 70% CPU (metrics-server), **PDB** keeps ≥ 1 pod during node drains

**Public endpoint URL:**
```bash
echo "http://$(kubectl get ingress maxim-gonik-app -n maxim-app \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
```
It is also printed in the summary of every app deployment run.

---

## Getting started

### Prerequisites
- AWS account, AWS CLI configured (`aws sts get-caller-identity`)
- Terraform ≥ 1.10, kubectl, Helm 3, Docker
- This repository on GitHub

### Step 1 – Bootstrap (once, from your computer)
```bash
cd terraform/bootstrap
terraform init && terraform apply
terraform output github_repository_variables
```

### Step 2 – Configure GitHub
1. **Settings → Environments → New environment** `dev` → add yourself as **Required reviewer**.
2. **Settings → Secrets and variables → Actions → Variables** – add:

| Variable | From |
|---|---|
| `AWS_REGION` | bootstrap output |
| `TF_STATE_BUCKET` | bootstrap output |
| `TF_PLAN_ROLE_ARN` | bootstrap output |
| `TF_APPLY_ROLE_ARN` | bootstrap output |
| `EKS_ADMIN_ARNS` *(optional)* | `["arn:aws:iam::<account>:user/<you>"]` – your kubectl access |

No secrets are needed – there are no AWS keys in GitHub.

### Step 3 – Deploy the infrastructure (Bonus 1 workflow)
**Actions → Infra - Terraform → Run workflow → `apply`** → approve the job.
It creates the whole stack (~15 min) and installs the platform add-ons.

### Step 4 – Connect the app workflow
```bash
cd terraform/envs/dev
terraform init -backend-config="bucket=<TF_STATE_BUCKET>"
terraform output github_repository_variables
```
Add `AWS_ROLE_ARN`, `ECR_REPOSITORY`, `EKS_CLUSTER_NAME` as GitHub variables.

### Step 5 – Deploy the app
Push any change under `app/` or `helm/maxim-gonik-app/` to `main`
(or **Actions → App - build & deploy → Run workflow**).
The run summary shows the **public URL**.

> Manual alternative (no CI): see [`app/README.md`](app/README.md) to build & push and
> [`helm/README.md`](helm/README.md) to deploy.

---

## CI/CD pipelines

### App – [`app-deploy.yml`](.github/workflows/app-deploy.yml)
Runs on push to `main` when `app/**` or the chart changes.

```
test ──────────────► build-push ─────────────────────► deploy
 hadolint             OIDC → ECR login                  OIDC → kubectl
 Python smoke test    skip if tag already exists        helm upgrade --atomic
 helm lint/template   build (Buildx + GHA cache)        helm test
                      Trivy scan – fail on CRITICAL     smoke test through the ALB
                      push  (tag = commit SHA)          (checks the NEW version answers)
```

### Infrastructure – [`terraform.yml`](.github/workflows/terraform.yml) (Bonus 1)

```
Pull request:  fmt → validate → tflint → checkov → plan → 💬 plan as PR comment
Push to main:  checks → plan → ⏸ manual approval → apply (reviewed plan) → ⏸ platform add-ons
               (platform add-ons also run when the plan has no changes)
Manual:        plan | apply | destroy (approval + type "destroy")
```

### Identity model (OIDC – no stored keys)

| Role | Who may assume it (`sub`) | Permissions |
|---|---|---|
| `github-terraform-plan` | PRs and `main` of this repo | Read-only + state bucket |
| `github-terraform-apply` | Only jobs in environment `dev` (human approval) | Admin |
| `github-actions-app-deploy` | `main` of this repo | Push to one ECR repo, describe one cluster, Kubernetes admin **only in namespace `maxim-app`** |

The trust policies match GitHub's **immutable OIDC subject**
(`repo:owner@<owner-id>/repo@<repo-id>:...`), so a deleted-and-recreated repository with the
same name can never assume these roles (variable `github_oidc_sub_prefix`).

All third-party actions are pinned to a full commit SHA, and both workflows use
`concurrency` so two runs never collide.

---

## Security

| Layer | Measures |
|---|---|
| CI/CD | GitHub OIDC (no keys), least-privilege roles, plan role read-only, apply only after approval, actions pinned to SHA, Trivy + checkov + hadolint gates |
| Container | multi-stage, slim base, non-root, read-only root FS, all capabilities dropped, seccomp |
| Kubernetes | Pod Security Admission `restricted` on the app namespace, no service account token, namespace-scoped CI access, Pod Identity |
| Network | nodes and pods only in private subnets, only the ALB is public, default security group locked |
| Nodes | IMDSv2 with hop limit 1, encrypted gp3, no SSH (SSM instead), ECR pull-only |
| Data | KMS-encrypted Kubernetes secrets, encrypted S3/ECR/EBS, TLS-only state bucket, `.gitignore` for state & secrets |

Accepted trade-offs for this dev environment are documented in
[`terraform/.checkov.yaml`](terraform/.checkov.yaml) (e.g. public API endpoint for
GitHub-hosted runners, AWS-managed encryption keys instead of KMS to save cost).

> HTTP only – no custom domain. In production: ACM certificate + HTTPS + redirect.

---

## Cost

Estimated for `us-east-1`, running 24/7:

| Resource | ~ USD / month |
|---|---|
| EKS control plane | 73 |
| 2 × t3.medium nodes (app + monitoring) | 60 |
| NAT gateway (+ data) | 33+ |
| ALB | 16+ |
| EBS, ECR, S3, KMS, logs | < 5 |
| **Total** | **~190 (≈ $6 / day)** |

Cost-aware choices: single NAT gateway, free S3 gateway endpoint, `upgrade_policy = STANDARD`
(no paid extended support), audit log only with 7-day retention, AES256 instead of KMS for
S3/ECR, lifecycle policies on S3 and ECR, gp3 disks, no DynamoDB lock table.
**Run `destroy` when you are done.**

---

## Design decisions

| Decision | Why |
|---|---|
| **One node group, in the private subnets only** | The assignment asks for one node group per subnet. Deliberate deviation for **security**: no node is reachable from the internet. A public node group can be added with a few lines. |
| 2 subnets per tier across 2 AZs | EKS requires ≥ 2 AZs; also high availability |
| Single NAT gateway | Saves ~$33/month; production would use one per AZ |
| Pod Identity instead of IRSA | Newer and simpler – no OIDC provider for the cluster |
| Access Entries instead of `aws-auth` | API-managed, cannot lock everyone out with a typo |
| Immutable ECR tags = commit SHA | Every running version is traceable; no `latest` |
| `helm upgrade --atomic` | Automatic rollback if the new version is unhealthy |
| Add-ons installed with Helm (script) | Kept out of the Terraform state; the same script runs locally and in CI |
| Partial S3 backend | No account ID hard-coded in Git |

---

## Bonus 2 – Monitoring

**kube-prometheus-stack** is installed by `scripts/install-platform.sh` (and therefore by the
Terraform workflow) in the `monitoring` namespace.

```
app.py  /metrics  (prometheus-flask-exporter)
   ▲  scrape every 30 s
ServiceMonitor  (Helm chart)
   ▲
Prometheus ───► Grafana  "Maxim Gonik App - RED dashboard"  (dashboard as code)
   │
   └──────────► Alertmanager  ◄── PrometheusRule: AppDown · HighErrorRate · HighLatency
```

| Part | Details |
|---|---|
| Metrics from the app | `flask_http_request_total`, `flask_http_request_duration_seconds` (histogram), `flask_http_request_exceptions_total`, `app_info{version}` |
| Cluster metrics | kube-state-metrics (pods, HPA, restarts), node-exporter, cAdvisor (CPU / memory) |
| Dashboard (**RED**) | request rate, 5xx error rate, latency p50/p95/p99, running version, running pods, HPA replicas, restarts, exceptions, CPU and memory per pod |
| Alerts | `AppDown` – no pod scrapeable for 2 min · `HighErrorRate` – > 5 % 5xx for 5 min · `HighLatency` – p95 > 0.5 s for 5 min |
| Everything as code | dashboard JSON, alert rules and scrape config live in the app Helm chart and are deployed by the app pipeline |

**Access** (not exposed to the internet):
```bash
kubectl get secret -n monitoring kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d
kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80       # Grafana    – http://localhost:3000 (admin)
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090  # Prometheus – http://localhost:9090
kubectl port-forward -n monitoring svc/kube-prometheus-stack-alertmanager 9093:9093 # Alertmanager
```

**Cost / dev choices:** 2-day retention, no persistent volume (data is lost if Prometheus
restarts), resource limits on every component, scraping of EKS-managed control-plane
components disabled (not reachable on EKS – would only create false alerts), no external
alert receiver (alerts are visible in Alertmanager; Slack/e-mail can be added in production).

**Permissions:** the app deploy role may create `ServiceMonitor` / `PrometheusRule` only in
`maxim-app` (Kubernetes RBAC group `github-app-deployers`, `helm/platform/app-deployer-rbac.yaml`).

---

## Testing & evidence

End-to-end run on a real AWS account (us-east-1). Every test below was executed and
captured; all screenshots are in [`docs/screenshots/`](docs/screenshots/).

### Summary

| # | Test | Result |
|---|---|---|
| 1 | Bootstrap: state bucket, OIDC provider, Terraform CI roles | ✅ 13 resources created |
| 2 | Pull request → Terraform plan posted as a PR comment, apply skipped | ✅ |
| 3 | Infra pipeline: plan → manual approval → apply → platform add-ons | ✅ 46 resources, ~20 min |
| 4 | `kubectl` access from a laptop (Access Entry), nodes in private subnets | ✅ 2 nodes `Ready`, 1 per AZ |
| 5 | App pipeline: test → build & scan → push → Helm deploy → smoke test via ALB | ✅ |
| 6 | App reachable from the internet through the ALB | ✅ |
| 7 | Image in ECR, tagged with the commit SHA | ✅ 49.6 MB (multi-stage) |
| 8 | Continuous deployment: a code change goes live with zero downtime | ✅ new version + new pods |
| 9 | Monitoring: RED dashboard, Prometheus targets, alert rules | ✅ |
| 10 | Alerting: scale the app to 0 → `AppDown` goes `PENDING` → `FIRING` | ✅ |
| 11 | Autoscaling: load test → HPA scales 2 → 3 → 4 pods | ✅ |
| 12 | Destroy through the pipeline (app + ALB first, then Terraform) | ✅ |

---

### 1. Bootstrap
Run once from a laptop: state bucket, GitHub OIDC provider and the two Terraform CI roles.
The output values are exactly the GitHub repository variables.

![bootstrap](docs/screenshots/01-bootstrap-apply.png)

### 2. Terraform plan on a pull request
A change to `terraform/` opened as a PR. The read-only role runs `plan` and the workflow
comments the result (`0 to add, 1 to change, 0 to destroy`). `Apply`, `Platform add-ons`
and `Destroy` are **skipped** – a pull request can never change AWS.

![plan comment](docs/screenshots/02-tf-plan-pr-comment.png)

### 3. Infrastructure pipeline with manual approval
`apply` waits for a required reviewer on the GitHub Environment `dev`; only that job can
assume the admin role.

![waiting for approval](docs/screenshots/03-tf-waiting-approval.png)

After approval: apply of the reviewed plan file, then the platform add-ons
(metrics-server, AWS Load Balancer Controller, app namespace, kube-prometheus-stack).

![pipeline success](docs/screenshots/04-tf-pipeline-success.png)

### 4. Cluster access from a laptop
Thanks to the EKS Access Entry for the IAM user. Both nodes are in the **private**
subnets – `10.0.1.x` (AZ a) and `10.0.2.x` (AZ b). All system and monitoring pods `Running`.

![kubectl nodes and pods](docs/screenshots/05-kubectl-nodes-pods.png)

### 5. Application pipeline
Triggered by a push to `app/**` (or manually with `gh workflow run app-deploy.yml`).
The run summary prints the public URL and the image tag (= short commit SHA).

![app pipeline](docs/screenshots/06-app-workflow-success.png)

The same run followed from the terminal with `gh run watch`:

![gh run watch](docs/screenshots/06b-app-workflow-cli.png)

### 6. The application on the internet
Version, environment and the name of the pod that answered are shown on the page –
refreshing alternates between the pods (ALB load balancing).

![app in browser](docs/screenshots/07-app-in-browser.png)

### 7. Image in ECR
Immutable tag = commit SHA, scan on push, 49.6 MB thanks to the multi-stage build.
`Last pulled` is about a minute after the push – the nodes pulling it.

![ECR](docs/screenshots/08-ecr-images.png)

### 8. Kubernetes resources
`Deployment 2/2`, `Service` of type `ClusterIP` (no external IP), `Ingress` with the ALB
address, `HPA` reading CPU from metrics-server.

![kubectl resources](docs/screenshots/09-kubectl-resources.png)

### 9. Continuous deployment
Changing one line in the template and pushing to `main` deployed a new version
automatically. The version **and** the pod name changed (new ReplicaSet) – rolling update,
no downtime.

![new version](docs/screenshots/10-new-version-deployed.png)

### 10. Grafana – RED dashboard
Request rate, 5xx error rate, latency p95, running version, pods, HPA replicas, restarts,
exceptions, CPU and memory per pod. The CPU graph shows three generations of pods – three
deployments.

![grafana](docs/screenshots/11-grafana-dashboard.png)

### 11. Prometheus scrapes the app
The `ServiceMonitor` from the Helm chart: `2/2 up`, one endpoint per pod (real VPC IPs).

![targets](docs/screenshots/12-prometheus-targets.png)

The three alert rules from the chart's `PrometheusRule`, all `INACTIVE`:

![alert rules](docs/screenshots/13-prometheus-alerts.png)

### 12. Alerting test – `AppDown`
The app was scaled to zero pods…

![scale to zero](docs/screenshots/13a-scale-to-zero.png)

…`AppDown` became `PENDING` (the `for: 2m` window prevents false alarms)…

![pending](docs/screenshots/13b-alert-pending.png)

…and then `FIRING`. Scaling back to 2 pods resolved it.

![firing](docs/screenshots/13c-alert-firing.png)

### 13. Autoscaling test – HPA
50 parallel clients against the ALB:

![load generator](docs/screenshots/15a-load-generator.png)

CPU rose above the 70 % target (of the requests) and the HPA scaled from 2 to 3 and then
to the maximum of 4 pods. `maxReplicas` caps the cost.

![HPA scale up](docs/screenshots/15-hpa-scale-up.png)

### 14. Destroy through the pipeline
Manual run with `action = destroy`, the confirmation text and an approval
(`gh workflow run terraform.yml -f action=destroy -f confirm_destroy=destroy`).
Without the exact confirmation text the job is skipped – nothing is deleted.

![destroy waiting for approval](docs/screenshots/14a-destroy-waiting-approval.png)

The workflow uninstalls the app first (so the controller deletes the ALB), then runs
`terraform destroy` – about 14 minutes. The bootstrap stack (state bucket, OIDC provider,
CI roles) stays, so the whole platform can be recreated with one approved run.

![destroy](docs/screenshots/14-tf-destroy.png)

---

## Cleanup

**With GitHub Actions:** **Actions → Infra - Terraform → Run workflow → `destroy`**, type
`destroy`, approve. The workflow removes the app (and its ALB) first, then destroys the stack.

**Locally:**
```bash
helm uninstall maxim-gonik-app -n maxim-app   # deletes the ALB first
terraform -chdir=terraform/envs/dev destroy
```

Finally (optional) empty the state bucket, including all versions, and run
`terraform destroy` in `terraform/bootstrap`.

> ⚠️ The ALB is created by the AWS Load Balancer Controller, not by Terraform.
> If it is not deleted first, the VPC cannot be destroyed.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Check the GitHub variables, the repo/branch name and that the apply job runs in environment `dev` |
| `kubectl`: `the server has asked for the client to provide credentials` | Add your IAM ARN to `EKS_ADMIN_ARNS` and re-apply |
| Ingress has no address | `kubectl logs -n kube-system deploy/aws-load-balancer-controller`; check the subnet tags |
| HPA shows `<unknown>` | metrics-server not ready yet: `kubectl get apiservice v1beta1.metrics.k8s.io` |
| Pod rejected: `violates PodSecurity "restricted"` | The namespace enforces `restricted`; fix the pod `securityContext` |
| Dashboard is empty | Generate traffic (see `helm/README.md`); check Prometheus → Status → Targets for the app |
| `ServiceMonitor` not created | kube-prometheus-stack must be installed **before** the app deploy (CRDs) – re-run the app workflow |
| Push fails: `tag already exists` | ECR tags are immutable – the workflow skips existing tags automatically |
| `terraform destroy` hangs on the VPC | The ALB still exists – uninstall the Helm release first |

---

## Real problems solved during the run

| Problem | Cause | Fix |
|---|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | The repository uses GitHub's **immutable OIDC subject** (`owner@id/repo@id`), the trust policy expected the old `owner/repo` form | Read the real format with `gh api repos/<owner>/<repo>/actions/oidc/customization/sub`; trust policies now use `github_oidc_sub_prefix` |
| `Input required and not supplied: aws-region` | Variables were created as **environment** variables – jobs outside the environment (`plan`) cannot see them | Moved them to **repository** variables (`gh variable set`) |
| `apply` used a wrong bucket name | Old example values left in the environment `dev` **override** repository variables | Deleted the environment variables (`gh variable delete --env dev`); the environment keeps only the reviewers |
| `install-platform.sh: Permission denied` | The execute bit was lost when the files were extracted on Windows | Run with `bash`, `git update-index --chmod=+x`; add-ons moved to their own job so they also run when the plan has no changes |
| hadolint `DL3025` failed the app pipeline | `HEALTHCHECK CMD` in shell form (older hadolint in the action) | Exec/JSON form for `HEALTHCHECK` |
| Grafana showed `1` as the running version | `app_info` is always 1; the version is a **label** | Stat panel shows the series name (`{{version}}`) |
| Approval a day later would have failed | The reviewed plan artifact is kept for 1 day only (it can contain secrets) | Cancelled and re-ran; approve soon after the plan |

![OIDC failure](docs/screenshots/troubleshooting/oidc-assume-role-denied.png)

