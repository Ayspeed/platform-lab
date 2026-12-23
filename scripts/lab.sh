#!/usr/bin/env bash
# lab.sh — gestion du cluster platform-lab sur WSL2.
#
# Les services k3s sont en demarrage manuel (systemctl disable) : ce script
# est le point d'entree unique pour lancer / arreter la plateforme.
#
# Usage :
#   lab.sh start    # demarre k3s, attend le node Ready et affiche l'etat
#   lab.sh stop     # arrete proprement k3s (l'etat sqlite/etcd persiste)
#   lab.sh status   # nodes + pods + applications ArgoCD
#   lab.sh apps     # etat des Applications ArgoCD uniquement
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export KUBECONFIG

wait_ready() {
  echo -n "Attente du node Ready "
  for _ in $(seq 1 60); do
    if kubectl get nodes 2>/dev/null | grep -q "Ready"; then
      echo " OK"
      return 0
    fi
    echo -n "."
    sleep 5
  done
  echo " TIMEOUT (5 min) — verifier : journalctl -u k3s -e" >&2
  return 1
}

cmd_status() {
  kubectl get nodes 2>/dev/null || { echo "k3s arrete."; exit 0; }
  echo "--- pods (non Running) ---"
  kubectl get pods -A 2>/dev/null | awk 'NR==1 || $3 !~ /^([0-9]+)\/\1$/' | head -15
  echo "--- applications ---"
  kubectl get applications.argoproj.io -n argocd \
    -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status' 2>/dev/null
}

case "${1:-}" in
  start)
    sudo systemctl start k3s
    wait_ready
    echo "Cluster pret. GitOps : ArgoCD resynchronise develop automatiquement."
    cmd_status
    ;;
  stop)
    sudo systemctl stop k3s
    echo "k3s arrete. L'etat du cluster est conserve (redemarrage rapide)."
    ;;
  status)  cmd_status ;;
  apps)
    kubectl get applications.argoproj.io -n argocd \
      -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'
    ;;
  *)
    echo "Usage : lab.sh {start|stop|status|apps}"
    echo "  start : demarre k3s (systemctl start) et attend le node Ready"
    echo "  stop  : arrete k3s (l'etat persiste)"
    echo "  status: vue d'ensemble (nodes, pods, apps ArgoCD)"
    echo "  apps  : Applications ArgoCD uniquement"
    exit 1
    ;;
esac
