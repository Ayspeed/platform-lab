# platform-lab

Plateforme interne (IDP) de laboratoire sur **K3s / WSL2**, déployée en **GitOps** avec ArgoCD :
sécurité, observabilité et IA locale, le tout décrit dans ce dépôt.

![GitOps](https://img.shields.io/badge/GitOps-ArgoCD-orange) ![Kubernetes](https://img.shields.io/badge/Kubernetes-K3s-blue) ![Security](https://img.shields.io/badge/Security-Kyverno%20%7C%20Falco%20%7C%20Trivy-green)

## Composants

| Domaine | Composant | Namespace | Chart (version fixée) |
|---------|-----------|-----------|------------------------|
| Réseau | Calico (CNI) | `calico-system` | non géré par ArgoCD (installé au bootstrap, `apps/calico` reste vide) |
| GitOps | ArgoCD (App of Apps) | `argocd` | `argo-cd 10.20.0` |
| PKI | cert-manager (`selfsigned-issuer` → `platform-lab-ca-issuer`) | `cert-manager` | `v1.17.4` |
| Secrets | Sealed Secrets (+ `grafana-admin` scellé) | `kube-system` | `2.22.0` |
| Admission | Kyverno + 3 politiques ([`policies/`](policies)) | `kyverno` | `3.9.2` |
| Runtime | Falco (driver `modern_ebpf`) — hiberné par défaut | `falco` | `4.22.0` |
| Métriques | kube-prometheus-stack (Prometheus, Grafana, Alertmanager) | `monitoring` | `68.5.0` |
| Logs | Loki (SingleBinary) | `monitoring` | `6.55.0` |
| Vulnérabilités | Trivy Operator | `trivy-system` | `0.38.1` |
| IA | Ollama (modèle `mistral`) — hiberné par défaut | `ai` | `1.96.0` |

Les versions de charts sont **pinnées à la version exacte déployée** : en GitOps, une
version flottante (`"*"`, `4.*`…) provoque des mises à jour silencieuses au sync suivant.
Une montée de version est un changement de code : PR + review + sync volontaire.

## Fonctionnement GitOps

Pattern **App of Apps** : [`cluster/argocd/app-of-apps.yaml`](cluster/argocd/app-of-apps.yaml) surveille
`cluster/argocd/apps/`, où chaque composant a son `Application`. Les valeurs Helm sont dans
[`apps/<composant>/values.yaml`](apps) et les politiques Kyverno dans [`policies/`](policies).
ArgoCD suit la branche **`develop`** avec synchronisation automatique, `prune` et `selfHeal`.

```
cluster/argocd/   app-of-apps + une Application par composant
apps/             values Helm (et manifests annexes, ex. ClusterIssuers cert-manager)
policies/         ClusterPolicies Kyverno
secrets/          SealedSecrets (chiffrés, versionnables), déployés par l'Application secrets
docs/adr/         décisions d'architecture
```

## Démarrage

Le lab ne démarre **pas** tout seul au boot de WSL : les services `k3s` sont en
démarrage manuel (`sudo systemctl disable k3s`) et [`scripts/lab.sh`](scripts/lab.sh)
est le point d'entrée quotidien :

```bash
scripts/lab.sh start    # k3s up + attente du node Ready + vue d'ensemble
scripts/lab.sh status    # nodes / pods / Applications ArgoCD
scripts/lab.sh stop     # arrêt propre (l'état du cluster persiste)
```

Mise en place initiale :

1. K3s sur WSL2 (Ubuntu 22.04), Calico à la place de Flannel.
2. `.wslconfig` (côté Windows) : cap mémoire 6 Gi + `autoMemoryReclaim=gradual`
   (la RAM inutilisée du lab revient à Windows en continu).
3. Installer ArgoCD une première fois à la main : il se gère ensuite lui-même via l'`Application` `argocd`.
4. Déclarer la racine GitOps :
   ```bash
   kubectl apply -n argocd -f cluster/argocd/app-of-apps.yaml
   ```
5. Le dépôt est public : ArgoCD n'a besoin d'aucun credential pour le lire.

Les interfaces sont exposées sur `argocd.platform.lab` et `grafana.platform.lab` (Ingress) ;
ces noms sont à résoudre localement (fichier `hosts`).

## Composants à la demande

Le lab tourne sur un seul nœud WSL2 (6 Gi de RAM après cap `.wslconfig`, 16 Gi sur l'hôte) :
les composants gourmands sont hibernés et ne se réveillent que par PR.

| Composant | État par défaut | Réveil |
|-----------|-----------------|--------|
| Ollama | `replicaCount: 0` — 0 pod, ~0 RAM, modèle conservé dans le PVC (pas de re-téléchargement) | [`apps/ai/values.yaml`](apps/ai/values.yaml) : `replicaCount: 1`, puis PR |
| Falco | Application rangée dans [`cluster/argocd/apps-disabled/`](cluster/argocd/apps-disabled) (hors du champ de l'app-of-apps → DaemonSet supprimé, driver eBPF déchargé, ~500 m CPU à vide économisés) | `git mv cluster/argocd/apps-disabled/falco.yaml cluster/argocd/apps/`, puis PR |
| ApplicationSet controller (ArgoCD) | `replicas: 0` — aucun ApplicationSet utilisé (pattern App of Apps) | inutile en l'état |

Le dossier `cluster/argocd/apps-disabled/` n'est pas surveillé par l'app-of-apps :
c'est le mode « hors tension » GitOps-native d'un composant sans état. Pour un
composant avec volume (Ollama), on préfère `replicaCount: 0` qui préserve les données.

Optimisations structurelles déjà en place : scan jobs Trivy bornés (`trivy.resources`,
concurrence 2), dex désactivé (pas de SSO), controller ArgoCD limité à 1 Gi. Les limits
du cluster restaient sur-allouées (~133 % de la RAM du nœud) : tout ne peut pas burster
en même temps, c'est un choix assumé pour un lab mono-nœud.

## Secrets

Le dépôt est public : **aucun secret en clair**, tout passe par Sealed Secrets
(`secrets/`, déployé par l'Application [`secrets`](cluster/argocd/apps/secrets.yaml)).
Portée *strict* par défaut : un secret scellé ne peut être déchiffré que pour le même
couple nom/namespace, et uniquement par ce cluster.

Sceller un nouveau secret :

```bash
# Le controller doit être joignable (récupère son certificat) :
kubeseal --fetch-cert > sealing-cert.pem

echo -n 'valeur' | kubeseal --raw --from-file=/dev/stdin --cert sealing-cert.pem \
  --namespace <ns> --name <secret-name>

# Ou sceller un Secret complet :
kubectl create secret generic <nom> --from-literal=<clé>=<valeur> -n <ns> --dry-run=client -o yaml \
  | kubeseal --cert sealing-cert.pem --format yaml > secrets/<nom>.yaml
```

Exemple concret : les identifiants admin Grafana ([`secrets/grafana-admin.yaml`](secrets/grafana-admin.yaml)),
consommés par le chart via `grafana.admin.existingSecret`. Pour récupérer le mot de passe :

```bash
kubectl get secret -n monitoring grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d
```

## Politiques Kyverno

| Politique | Sévérité | Mode |
|-----------|----------|------|
| `disallow-latest-tag` | medium | Audit |
| `disallow-privileged-containers` | high | Audit |
| `require-resource-limits` | medium | Audit (namespaces plateforme exclus) |

> **À savoir** : les trois politiques sont en mode **Audit** (constat, pas blocage) et
> `require-resource-limits` exclut les namespaces de la plateforme (`argocd`, `monitoring`,
> `kyverno`…). Elles ne contraignent donc aujourd'hui que les namespaces applicatifs
> futurs. Le passage en `Enforce` est une décision à prendre avec un collecteur d'alertes
> en amont (voir feuille de route), sinon les violations ne sont visibles qu'en allant les
> chercher dans les PolicyReports.

## Workflow Git

- `develop` : intégration, suivie par ArgoCD. `main` : releases taguées (`v0.1.0` → `v0.3.0`).
- Branches : `<type>/<nom-en-kebab-case>` avec `feat`, `fix`, `docs`, `chore`, `hotfix`, `refactor`, `test`.
- Commits : [Conventional Commits](https://www.conventionalcommits.org/), par exemple `feat(monitoring): add loki datasource`.
- `main` et `develop` sont protégées par ruleset : pull request obligatoire et check `lint` (nom de branche + format des commits) ; historique linéaire sur `main`.
- Une release est une PR `develop` → `main`.

## Limites connues

Choisies et documentées dans [`docs/adr/`](docs/adr/README.md) :

- Loki en mode SingleBinary sans caches (mémoire limitée) : [ADR 0002](docs/adr/0002-loki-single-binary-sans-cache.md).
- Kyverno affiche un `OutOfSync` en amont, ignoré côté ArgoCD : [ADR 0003](docs/adr/0003-kyverno-ignore-differences-crd.md).
- `node-exporter` désactivé, incompatible avec WSL2 : [ADR 0004](docs/adr/0004-node-exporter-desactive-wsl2.md).

## Feuille de route

- [ ] Collecteur de logs (Loki est déployé mais ne reçoit encore rien).
- [ ] Open WebUI devant Ollama (nécessite Ollama réveillé).
- [ ] k8sgpt branché sur Ollama pour analyser les erreurs du cluster (nécessite Ollama réveillé).
