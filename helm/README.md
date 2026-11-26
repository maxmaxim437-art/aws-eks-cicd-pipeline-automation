# Helm – Application Deployment

```
helm/
├── maxim-gonik-app/          # Chart of the Flask application
│   ├── Chart.yaml
│   ├── values.yaml
│   └── templates/
│       ├── _helpers.tpl         # shared names / labels
│       ├── deployment.yaml      # pods, probes, security, zone spreading
│       ├── service.yaml         # ClusterIP (internal)
│       ├── ingress.yaml         # public ALB via AWS Load Balancer Controller
│       ├── serviceaccount.yaml
│       ├── hpa.yaml             # 2-4 pods at 70% CPU
│       ├── pdb.yaml             # min 1 pod during node drains
│       ├── servicemonitor.yaml  # Prometheus scraping (monitoring bonus)
│       ├── NOTES.txt            # prints the public URL
│       └── tests/test-connection.yaml
└── platform/                 # Values for cluster add-ons
    ├── aws-load-balancer-controller-values.yaml
    └── metrics-server-values.yaml
```

## Request flow

```
User ──HTTP:80──► ALB (public subnets) ──target-type ip──► Pod :5000 (private subnets)
```

## 1. Install the platform components (once per cluster)

```bash
./scripts/install-platform.sh
```

Installs **metrics-server** (for the HPA) and the **AWS Load Balancer Controller**
(turns the Ingress into an ALB). The controller gets its AWS permissions through
the EKS Pod Identity association created by Terraform.

## 2. Deploy the application

```bash
ECR_URL=$(terraform -chdir=terraform/envs/dev output -raw ecr_repository_url)
IMAGE_TAG=<image-tag-in-ecr>

helm upgrade --install maxim-gonik-app ./helm/maxim-gonik-app \
  --namespace maxim-app --create-namespace \
  --set image.repository=$ECR_URL \
  --set image.tag=$IMAGE_TAG \
  --wait --atomic --timeout 5m

helm test maxim-gonik-app -n maxim-app
```

`--atomic` rolls back automatically if the release does not become healthy.

## 3. Public endpoint URL

```bash
echo "http://$(kubectl get ingress maxim-gonik-app -n maxim-app \
  -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
```

The ALB needs 2–3 minutes to become active after the first install.

## Best practices in the chart

| Area | What |
|---|---|
| Availability | 2+ replicas, spread across AZs, PDB, zero-downtime rolling update (`maxUnavailable: 0`) |
| Graceful shutdown | `preStop` sleep + short ALB deregistration delay → no 502s during deploys |
| Health | readiness + liveness probes on `/health`; ALB health check on `/health` |
| Security | non-root, read-only root filesystem, all capabilities dropped, seccomp, no service account token (Pod Security Standard *restricted*) |
| Resources | requests and limits on every container |
| Scaling | HPA on CPU (needs metrics-server) |
| Networking | Service is internal (ClusterIP); only the ALB is public; traffic goes straight to pod IPs |
| Traceability | image tag = commit SHA, shown on the page and in pod labels |

> HTTP only (no custom domain). In production: ACM certificate + HTTPS listener + HTTP→HTTPS redirect.

## Remove

```bash
helm uninstall maxim-gonik-app -n maxim-app   # deletes the ALB - do this before terraform destroy
```
