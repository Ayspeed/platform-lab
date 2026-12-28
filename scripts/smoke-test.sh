#!/usr/bin/env bash
# smoke-test.sh — verify the platform-lab cluster converged after `lab.sh start`.
# Exit code 0 when every check passes, 1 otherwise.
set -uo pipefail

KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export KUBECONFIG

FAILED=0
pass() { printf '✅ %s\n' "$1"; }
fail() { printf '❌ %s\n' "$1" >&2; FAILED=1; }
section() { printf '\n== %s ==\n' "$1"; }

if ! kubectl get nodes >/dev/null 2>&1; then
  echo "❌ Kubernetes API unreachable via $KUBECONFIG" >&2
  exit 1
fi
pass "Kubernetes API reachable"

section "Nodes"
if kubectl get nodes --no-headers 2>/dev/null |
  awk '$2 == "Ready" { found = 1 } END { exit !found }'; then
  pass "node Ready"
else
  fail "no Ready node"
fi

section "ArgoCD Applications"
apps=$(kubectl get applications.argoproj.io -n argocd \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status' \
  --no-headers 2>/dev/null)
if [ -z "$apps" ]; then
  fail "no ArgoCD Applications found"
else
  bad=$(printf '%s\n' "$apps" | awk '$2 != "Synced" || $3 != "Healthy"')
  if [ -z "$bad" ]; then
    pass "all Applications Synced/Healthy"
  else
    fail "Applications not Synced/Healthy:"
    printf '%s\n' "$bad" | sed 's/^/   /'
  fi
fi

missing=""
for app in app-of-apps argocd cert-manager cert-manager-pki demo kyverno monitoring ollama policies sealed-secrets secrets; do
  printf '%s\n' "$apps" |
    awk -v app="$app" '$1 == app { found = 1 } END { exit !found }' ||
    missing="$missing $app"
done
if [ -z "$missing" ]; then
  pass "required Applications present"
else
  fail "missing Applications:$missing"
fi

section "Pods"
badpods=$(kubectl get pods -A --no-headers 2>/dev/null | awk '
  {
    split($3, ready, "/")
    if ($4 == "Running") {
      if (ready[1] != ready[2]) print
    } else if ($4 != "Completed" && $4 != "Succeeded") {
      print
    }
  }')
if [ -z "$badpods" ]; then
  pass "all pods Running/Completed"
else
  fail "pods not healthy:"
  printf '%s\n' "$badpods" | sed 's/^/   /'
fi

section "Core rollouts"
check_rollout() {
  local ns=$1 ref=$2
  if kubectl -n "$ns" rollout status "$ref" --timeout=60s >/dev/null 2>&1; then
    pass "rollout $ns/$ref"
  else
    fail "rollout $ns/$ref"
  fi
}

check_rollout argocd deployment/argocd-server
check_rollout argocd deployment/argocd-repo-server
check_rollout argocd statefulset/argocd-application-controller
check_rollout cert-manager deployment/cert-manager
check_rollout cert-manager deployment/cert-manager-webhook
check_rollout kyverno deployment/kyverno-admission-controller
check_rollout monitoring deployment/monitoring-grafana
check_rollout monitoring statefulset/prometheus-monitoring-kube-prometheus-prometheus
check_rollout kube-system deployment/sealed-secrets-controller
check_rollout kube-system deployment/coredns
check_rollout demo deployment/demo-app

section "Policies and secrets"
missing_policies=""
for policy in disallow-latest-tag disallow-privileged-containers require-resource-limits; do
  kubectl get clusterpolicy "$policy" >/dev/null 2>&1 || missing_policies="$missing_policies $policy"
done
if [ -z "$missing_policies" ]; then
  pass "Kyverno ClusterPolicies present"
else
  fail "missing ClusterPolicies:$missing_policies"
fi

if kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  pass "grafana-admin Secret materialized"
else
  fail "grafana-admin Secret missing (SealedSecret not decrypted?)"
fi

echo
if [ "$FAILED" -eq 0 ]; then
  echo "✅ smoke test passed"
else
  echo "❌ smoke test failed" >&2
fi
exit "$FAILED"
