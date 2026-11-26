#!/usr/bin/env bash
# ------------------------------------------------------------
# Installs the cluster platform components with Helm:
#   1. metrics-server                 (needed by the HPA)
#   2. AWS Load Balancer Controller   (turns the Ingress into a public ALB)
#   3. The app namespace (Pod Security "restricted") + RBAC for the CI role
#   4. kube-prometheus-stack            (Bonus 2 - Prometheus, Grafana, Alertmanager)
#
# Idempotent: safe to run again (helm upgrade --install).
# Usage:  ./scripts/install-platform.sh
# ------------------------------------------------------------
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="${TF_DIR:-$ROOT_DIR/terraform/envs/dev}"
APP_NAMESPACE="${APP_NAMESPACE:-maxim-app}"

METRICS_SERVER_VERSION="3.14.0"
LB_CONTROLLER_VERSION="3.7.0"
KUBE_PROMETHEUS_STACK_VERSION="94.0.0"
MONITORING_NAMESPACE="${MONITORING_NAMESPACE:-monitoring}"

echo ">> Reading Terraform outputs from $TF_DIR"
CLUSTER_NAME="$(terraform -chdir="$TF_DIR" output -raw eks_cluster_name)"
AWS_REGION="$(terraform -chdir="$TF_DIR" output -raw aws_region)"
VPC_ID="$(terraform -chdir="$TF_DIR" output -raw vpc_id)"

echo ">> Connecting kubectl to $CLUSTER_NAME ($AWS_REGION)"
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"

echo ">> Adding Helm repositories"
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ --force-update
helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update

echo ">> Installing metrics-server $METRICS_SERVER_VERSION"
helm upgrade --install metrics-server metrics-server/metrics-server \
  --namespace kube-system \
  --version "$METRICS_SERVER_VERSION" \
  --values "$ROOT_DIR/helm/platform/metrics-server-values.yaml" \
  --wait --timeout 5m

echo ">> Installing AWS Load Balancer Controller $LB_CONTROLLER_VERSION"
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --version "$LB_CONTROLLER_VERSION" \
  --values "$ROOT_DIR/helm/platform/aws-load-balancer-controller-values.yaml" \
  --set clusterName="$CLUSTER_NAME" \
  --set region="$AWS_REGION" \
  --set vpcId="$VPC_ID" \
  --wait --timeout 5m

echo ">> Creating the application namespace $APP_NAMESPACE"
# The GitHub Actions role may only work INSIDE this namespace, so it cannot create it.
# Pod Security Admission "restricted" rejects any pod that is not hardened.
kubectl create namespace "$APP_NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
kubectl label namespace "$APP_NAMESPACE" --overwrite \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted

echo ">> Applying RBAC for the GitHub Actions deploy role"
kubectl apply -f "$ROOT_DIR/helm/platform/app-deployer-rbac.yaml"

echo ">> Installing kube-prometheus-stack $KUBE_PROMETHEUS_STACK_VERSION (monitoring)"
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace "$MONITORING_NAMESPACE" --create-namespace \
  --version "$KUBE_PROMETHEUS_STACK_VERSION" \
  --values "$ROOT_DIR/helm/platform/kube-prometheus-stack-values.yaml" \
  --wait --timeout 10m

echo ">> Done"
kubectl get deployment -n kube-system metrics-server aws-load-balancer-controller
kubectl get namespace "$APP_NAMESPACE" --show-labels
kubectl get pods -n "$MONITORING_NAMESPACE"

cat <<EOT

Grafana:   kubectl port-forward -n $MONITORING_NAMESPACE svc/kube-prometheus-stack-grafana 3000:80
           http://localhost:3000   user: admin
           password: kubectl get secret -n $MONITORING_NAMESPACE kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d
Prometheus: kubectl port-forward -n $MONITORING_NAMESPACE svc/kube-prometheus-stack-prometheus 9090:9090
EOT
