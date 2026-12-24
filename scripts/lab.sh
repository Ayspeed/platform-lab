#!/usr/bin/env bash
# lab.sh — manage the platform-lab cluster on WSL2.
#
# k3s services are set to manual start (systemctl disable): this script is the
# single entry point to start / stop the platform. Only one k3s instance can run
# at a time on this host (kubelet ports 10248/10250 are shared with k3s-paip).
#
# Usage:
#   lab.sh start    # start k3s, wait for node Ready and print an overview
#   lab.sh stop     # stop k3s and clean up its containers (cluster state persists)
#   lab.sh status   # nodes + pods + ArgoCD Applications
#   lab.sh apps     # ArgoCD Applications only
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export KUBECONFIG
KILLALL=/usr/local/bin/k3s-killall.sh

wait_ready() {
  echo -n "Waiting for node Ready "
  for _ in $(seq 1 60); do
    if kubectl get nodes --no-headers 2>/dev/null |
      awk '$2 == "Ready" { found = 1 } END { exit !found }'; then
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
  kubectl get pods -A 2>/dev/null |
    awk 'NR == 1 { print; next }
         { split($3, ready, "/"); if (ready[1] != ready[2] && $4 != "Completed" && $4 != "Succeeded") print }' |
    head -15
  echo "--- applications ---"
  kubectl get applications.argoproj.io -n argocd \
    -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status' 2>/dev/null
}

case "${1:-}" in
  start)
    if systemctl is-active --quiet k3s-paip; then
      echo "error: k3s-paip is running — stop it first: ~/PAIP/labs/k3s-local/paip.sh stop" >&2
      exit 1
    fi
    sudo systemctl start k3s
    wait_ready
    echo "Cluster ready. GitOps: ArgoCD resyncs develop automatically."
    cmd_status
    ;;
  stop)
    sudo systemctl stop k3s
    sudo "$KILLALL"
    echo "k3s stopped and containers cleaned. Cluster state is preserved."
    echo "Note: k3s-killall also stops k3s-paip if it was running."
    ;;
  status)  cmd_status ;;
  apps)
    kubectl get applications.argoproj.io -n argocd \
      -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'
    ;;
  *)
    echo "Usage: lab.sh {start|stop|status|apps}"
    echo "  start : start k3s (systemctl start) and wait for node Ready"
    echo "  stop  : stop k3s and clean up containers (state persists)"
    echo "  status: overview (nodes, pods, ArgoCD apps)"
    echo "  apps  : ArgoCD Applications only"
    exit 1
    ;;
esac
