# Helm – Application Deployment

```
helm/
├── maxim-gonik-app/          # Chart of the Flask application
│   ├── Chart.yaml
│   ├── values.yaml
│   ├── dashboards/flask-app.json # Grafana dashboard as code
│   └── templates/
│       ├── _helpers.tpl         # shared names / labels
│       ├── deployment.yaml      # pods, probes, security, zone spreading
│       ├── service.yaml         # ClusterIP (internal)
│       ├── ingress.yaml         # public ALB via AWS Load Balancer Controller
│       ├── serviceaccount.yaml
│       ├── hpa.yaml             # 2-4 pods at 70% CPU
│       ├── pdb.yaml             # min 1 pod during node drains
│       ├── servicemonitor.yaml  # Prometheus scrapes /metrics (Bonus 2)
│       ├── prometheusrule.yaml  # Alerts: AppDown, HighErrorRate, HighLatency (Bonus 2)
│       ├── grafana-dashboard.yaml # Dashboard ConfigMap, loaded by Grafana (Bonus 2)
│       ├── NOTES.txt            # prints the public URL
│       └── tests/test-connection.yaml
└── platform/                 # Cluster add-ons (installed by scripts/install-platform.sh)
    ├── aws-load-balancer-controller-values.yaml
    ├── metrics-server-values.yaml
    ├── kube-prometheus-stack-values.yaml   # Bonus 2
    └── app-deployer-rbac.yaml              # CI role may manage ServiceMonitor/PrometheusRule in maxim-app
```

## Request flow

```
User ──HTTP:80──► ALB (public subnets) ──target-type ip──► Pod :5000 (private subnets)
```

## 1. Install the platform components (once per cluster)

```bash
./scripts/install-platform.sh
```

Installs **metrics-server** (for the HPA), the **AWS Load Balancer Controller**
(turns the Ingress into an ALB), the `maxim-app` namespace (Pod Security `restricted`) and
**kube-prometheus-stack** (monitoring). The controller gets its AWS permissions through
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

## Monitoring (Bonus 2)

| Object | What |
|---|---|
| `ServiceMonitor` | Prometheus scrapes `/metrics` of every pod every 30 s |
| `PrometheusRule` | `AppDown` (2 min), `HighErrorRate` (> 5 % 5xx, 5 min), `HighLatency` (p95 > 0.5 s, 5 min) |
| Dashboard ConfigMap | `dashboards/flask-app.json` – request rate, error rate, latency p50/p95/p99, version, pods, HPA, restarts, CPU, memory |

`ServiceMonitor` and `PrometheusRule` are rendered only if the Prometheus Operator CRDs
exist (`.Capabilities.APIVersions.Has`), so the chart also installs on a cluster without monitoring.

```bash
# Grafana (user: admin)
kubectl get secret -n monitoring kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d
kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80     # http://localhost:3000

# Prometheus (targets, alerts)
kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090 # http://localhost:9090
```

Generate some traffic to see the graphs move:
```bash
URL=http://$(kubectl get ingress maxim-gonik-app -n maxim-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
for i in $(seq 1 500); do curl -s -o /dev/null "$URL/"; done
```

## Remove

```bash
helm uninstall maxim-gonik-app -n maxim-app   # deletes the ALB - do this before terraform destroy
```
