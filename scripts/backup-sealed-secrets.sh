#!/usr/bin/env bash
# Export the Sealed Secrets controller key pair for disaster recovery.
#
# The output contains PRIVATE KEYS: keep it offline and encrypted, never commit it.
# Without this key, every SealedSecret in the repository becomes undecryptable.
#
# Usage: scripts/backup-sealed-secrets.sh [output-dir]
set -euo pipefail

KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export KUBECONFIG

DIR="${1:-$HOME/sealed-secrets-backup}"
umask 077
mkdir -p "$DIR"
OUT="$DIR/sealed-secrets-key.yaml"

kubectl get secret -n kube-system \
  -l sealedsecrets.bitnami.com/sealed-secrets-key \
  -o yaml > "$OUT"
chmod 600 "$OUT"

echo "Backup written to $OUT"
echo "It contains private keys: store it offline and encrypted, never in Git."
