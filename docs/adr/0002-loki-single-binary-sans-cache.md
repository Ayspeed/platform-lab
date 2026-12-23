# 0002 — Loki en SingleBinary, caches désactivés

- **Statut** : accepted
- **Date** : 2026-07-13

## Contexte

Le chart Loki v6 exige une configuration explicite : `schemaConfig`, et en mode `SingleBinary` les réplicas
`read`, `write` et `backend` doivent être mis à 0, sinon la validation du chart échoue
(« both single binary and simple scalable targets have replicas »).
Le lab tourne sur une seule machine WSL2 : le pod `chunks-cache` restait en `Pending`
faute de mémoire.

## Décision

- `deploymentMode: SingleBinary`, stockage `filesystem`, schéma `tsdb` / `v13`.
- `read`, `write`, `backend` à 0 réplica.
- `chunksCache` et `resultsCache` désactivés.

## Alternatives écartées

- **Simple Scalable** : conçu pour du stockage objet et plusieurs nœuds, disproportionné pour un lab mono-nœud.
- **Garder les caches** : indisponibles faute de mémoire sur la machine hôte.

## Conséquences

- Pas de haute disponibilité ni de montée en charge de Loki ; acceptable pour un lab.
- Les performances de requête sont réduites sans cache.
- Aucun collecteur de logs n'est encore déployé : Loki est prêt mais ne reçoit rien (voir la feuille de route du README).
