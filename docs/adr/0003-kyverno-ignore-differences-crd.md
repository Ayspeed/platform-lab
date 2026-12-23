# 0003 — Kyverno : ignorer le diff des CRDs dans ArgoCD

- **Statut** : accepted
- **Date** : 2026-07-13

## Contexte

Après chaque déploiement, le job `kyverno-migrate-resources` modifie les CRDs de Kyverno.
ArgoCD y voit une dérive permanente et affiche l'application `kyverno` en `OutOfSync`, alors qu'elle est saine.
Problème connu en amont : [kyverno/kyverno#9282](https://github.com/kyverno/kyverno/issues/9282).
Par ailleurs, les annotations des CRDs dépassent la limite de 262144 octets du client-side apply.

## Décision

Dans `cluster/argocd/apps/kyverno.yaml` :

- `ignoreDifferences` sur `/spec` de toutes les `CustomResourceDefinition` (`apiextensions.k8s.io`) ;
- `ServerSideApply=true` dans les `syncOptions`.

`ServerSideApply=true` est aussi activé pour l'application `trivy` (CRDs volumineuses).

## Alternatives écartées

- **Supprimer le job de migration** : il fait partie du chart, ce serait un fork de fait.
- **Laisser l'application en OutOfSync** : un état rouge permanent masque les vraies dérives.

## Conséquences

- Un changement réel de `/spec` d'une CRD n'est plus détecté par ArgoCD : les montées de version de Kyverno doivent être vérifiées à la main.
- Si le correctif est livré en amont, retirer `ignoreDifferences` et passer cette ADR en `superseded`.
