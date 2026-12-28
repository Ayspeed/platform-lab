#!/usr/bin/env bash
# Render every pinned Helm chart and validate Kubernetes manifests.
# Requires: helm, kubeconform (both installed in CI validate workflow).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

render() {
  local name=$1 repo=$2 chart=$3 version=$4 values=$5 namespace=$6
  helm template "$name" "$chart" --repo "$repo" --version "$version" \
    -n "$namespace" -f "$values" > "$OUT/$name.yaml"
}

render argocd https://argoproj.github.io/argo-helm argo-cd 10.20.0 \
  apps/argocd/values.yaml argocd
render cert-manager https://charts.jetstack.io cert-manager v1.17.4 \
  apps/cert-manager/values.yaml cert-manager
render kyverno https://kyverno.github.io/kyverno kyverno 3.9.2 \
  apps/kyverno/values.yaml kyverno
render loki https://grafana.github.io/helm-charts loki 6.55.0 \
  apps/monitoring/loki/values.yaml monitoring
render monitoring https://prometheus-community.github.io/helm-charts kube-prometheus-stack 68.5.0 \
  apps/monitoring/values.yaml monitoring
render ollama https://otwld.github.io/ollama-helm ollama 1.96.0 \
  apps/ai/values.yaml ai
render trivy https://aquasecurity.github.io/helm-charts trivy-operator 0.38.1 \
  apps/trivy/values.yaml trivy-system

kubeconform -strict -summary -ignore-missing-schemas \
  "$OUT"/*.yaml \
  cluster/argocd/app-of-apps.yaml \
  cluster/argocd/apps/*.yaml \
  manifests/cert-manager/*.yaml \
  demo/*.yaml \
  policies/*.yaml
