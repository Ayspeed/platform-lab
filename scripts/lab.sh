#!/usr/bin/env bash
# lab.sh — manage the platform-lab cluster on WSL2.
#
# k3s services are set to manual start (systemctl disable): this script is the
# single entry point to start / stop the platform.
#
# Usage:
#   lab.sh start    # start k3s, wait for node Ready and print an overview
#   lab.sh stop     # clean stop (sqlite/etcd state persists)
#   lab.sh status   # nodes + pods + ArgoCD Applications
#   lab.sh apps     # ArgoCD Applications only
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export KUBECONFIG

wait_ready() {
  echo -n "Waiting for node Ready "
  for _ in $(seq 1 60); do
    if kubectl get nodes 2>/dev/null | grep -q "Ready"; then
      echo " OK"
      return 0
    fi
    echo -n "."
    sleep 5
  done
  echo " TIMEOUT (5 min) — check: journalctl -u k3s -e" >&2
  return 1
}

cmd_status() {
  kubectl get nodes 2>/dev/null || { echo "k3s is stopped."; exit 0; }
  echo "--- pods (not Running) ---"
  kubectl get pods -A 2>/dev/null | awk 'NR==1 || $3 !~ /^([0-9]+)\/\1$/' | head -15
  echo "--- applications ---"
  kubectl get applications.argoproj.io -n argocd \
    -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status' 2>/dev/null
}

case "${1:-}" in
  start)
    sudo systemctl start k3s
    wait_ready
    echo "Cluster ready. GitOps: ArgoCD resyncs develop automatically."
    cmd_status
    ;;
  stop)
    sudo systemctl stop k3s
    echo "k3s stopped. Cluster state is preserved (fast restart)."
    ;;
  status)  cmd_status ;;
  apps)
    kubectl get applications.argoproj.io -n argocd \
      -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'
    ;;
  *)
    echo "Usage: lab.sh {start|stop|status|apps}"
    echo "  start : start k3s (systemctl start) and wait for node Ready"
    echo "  stop  : stop k3s (state persists)"
    echo "  status: overview (nodes, pods, ArgoCD apps)"
    echo "  apps  : ArgoCD Applications only"
    exit 1
    ;;
esac
