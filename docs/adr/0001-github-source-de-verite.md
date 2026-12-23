# 0001 — GitHub comme source de vérité GitOps

- **Statut** : accepted
- **Date** : 2026-09 (consignée a posteriori)

## Contexte

Le dépôt a d'abord vécu sur GitLab (`bc-devops/platform-lab`). Son dernier commit date du 2026-07-13 ;
le travail suivant (CI, rulesets) a eu lieu sur GitHub (`Ayspeed/platform-lab`), dont l'historique contient
celui de GitLab plus les commits ultérieurs. Les manifests ArgoCD pointaient pourtant encore vers GitLab :
le cluster suivait une copie figée et ne voyait aucun changement poussé sur GitHub.

## Décision

GitHub est la seule source de vérité. Toutes les `Application` ArgoCD (et l'`app-of-apps`) pointent vers
`https://github.com/Ayspeed/platform-lab.git`, branche `develop`. Le dépôt étant public, aucun credential
n'est nécessaire côté ArgoCD.

## Alternatives écartées

- **Rester sur GitLab** : le projet y est gelé, et les protections de branches et la CI sont déjà configurées sur GitHub.
- **Miroir bidirectionnel** : deux sources à synchroniser pour aucun bénéfice sur un dépôt personnel.

## Conséquences

- Le dépôt est public : aucun secret en clair, tout passe par Sealed Secrets (`secrets/`).
- Une migration de dépôt doit toujours inclure la mise à jour des `repoURL` ArgoCD, sinon la synchronisation continue silencieusement sur l'ancien dépôt.
- Le projet GitLab doit être archivé pour éviter toute confusion.
