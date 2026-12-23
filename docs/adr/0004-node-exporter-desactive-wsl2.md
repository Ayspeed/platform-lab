# 0004 — node-exporter désactivé sous WSL2

- **Statut** : accepted
- **Date** : 2026-07-13

## Contexte

Le cluster tourne sur WSL2. Le pod `node-exporter` de kube-prometheus-stack échoue au démarrage
(`CreateContainerError`) : `path "/" is mounted on "/" but it is not a shared or slave mount`.
Le montage de `/` de WSL2 n'est pas compatible avec le `hostRoot` propagé que demande le chart.

## Décision

`nodeExporter.enabled: false` dans `apps/monitoring/values.yaml`, avec un commentaire renvoyant vers cette ADR.

## Alternatives écartées

- **Remonter `/` en `rshared` dans WSL2** : modification du système hôte, fragile et non reproductible depuis le dépôt.
- **Retirer le montage `hostRoot`** : métriques disque incomplètes ou fausses.

## Conséquences

- Pas de métriques système du nœud (CPU, mémoire, disque de l'hôte) dans Prometheus ; seules les métriques Kubernetes (kube-state-metrics, kubelet/cAdvisor) restent disponibles.
- Sur un cluster non-WSL2, cette décision ne s'applique pas : réactiver le composant.
