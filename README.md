# platform-lab

Internal developer platform (IDP) lab on **K3s / WSL2**, deployed with **GitOps** (ArgoCD):
security, observability and local AI, all described in this repository.

![GitOps](https://img.shields.io/badge/GitOps-ArgoCD-orange) ![Kubernetes](https://img.shields.io/badge/Kubernetes-K3s-blue) ![Security](https://img.shields.io/badge/Security-Kyverno%20%7C%20Falco%20%7C%20Trivy-green)

## Components

| Domain | Component | Namespace | Chart (pinned version) |
|--------|-----------|-----------|------------------------|
| Network | Calico (CNI) | `calico-system` | not managed by ArgoCD (installed at bootstrap, `apps/calico` stays empty) |
| GitOps | ArgoCD (App of Apps) | `argocd` | `argo-cd 10.20.0` |
| PKI | cert-manager (`selfsigned-issuer` → `platform-lab-ca-issuer`) | `cert-manager` | `v1.17.4` |
| Secrets | Sealed Secrets (+ sealed `grafana-admin`) | `kube-system` | `2.22.0` |
| Admission | Kyverno + 3 policies ([`policies/`](policies), Application `policies`) | `kyverno` | `3.9.2` |
| Runtime | Falco (`modern_ebpf` driver) — hibernated by default | `falco` | `4.22.0` |
| Metrics | kube-prometheus-stack (Prometheus, Grafana, Alertmanager) | `monitoring` | `68.5.0` |
| Logs | Loki (SingleBinary) — parked in `apps-disabled/` by default | `monitoring` | `6.55.0` |
| Vulnerabilities | Trivy Operator | `trivy-system` | `0.38.1` |
| AI | Ollama (`mistral` model) — hibernated by default | `ai` | `1.96.0` |

Chart versions are **pinned to the exact deployed version**: in GitOps, a floating
version (`"*"`, `4.*`…) triggers silent upgrades on the next sync. A version bump is
a code change: PR + review + deliberate sync.

## How GitOps works

**App of Apps** pattern: [`cluster/argocd/app-of-apps.yaml`](cluster/argocd/app-of-apps.yaml)
watches `cluster/argocd/apps/`, where each component has its own `Application`. Helm values
live in [`apps/<component>/values.yaml`](apps) and Kyverno policies in [`policies/`](policies).
ArgoCD tracks the **`develop`** branch with automated sync, `prune` and `selfHeal`.

```
cluster/argocd/   app-of-apps + one Application per component
apps/             Helm values
manifests/        plain manifests deployed by their own Applications (cert-manager PKI)
policies/         Kyverno ClusterPolicies, deployed by the policies Application
secrets/          SealedSecrets (encrypted, safe to commit), deployed by the secrets Application
tests/kyverno/    Kyverno policy tests (kyverno test)
scripts/          lab.sh, validate-helm.sh, backup-sealed-secrets.sh
docs/adr/         architecture decisions
```

## Getting started

The lab does **not** start on its own at WSL boot: the `k3s` services are set to manual
startup (`sudo systemctl disable k3s`) and [`scripts/lab.sh`](scripts/lab.sh) is the daily
entry point:

```bash
scripts/lab.sh start    # k3s up + wait for node Ready + overview
scripts/lab.sh status    # nodes / pods / ArgoCD Applications
scripts/lab.sh stop     # clean shutdown (cluster state persists)
```

Initial setup:

1. K3s on WSL2 (Ubuntu 22.04), Calico instead of Flannel.
2. `.wslconfig` (Windows side): 6 Gi memory cap + `autoMemoryReclaim=gradual`
   (unused lab RAM is returned to Windows continuously).
3. Install ArgoCD once by hand: it then manages itself through the `argocd` `Application`.
4. Declare the GitOps root:
   ```bash
   kubectl apply -n argocd -f cluster/argocd/app-of-apps.yaml
   ```
5. The repository is public: ArgoCD needs no credentials to read it.

No Ingress controller is deployed (K3s runs with `--disable=traefik`); expose the UIs
locally with `port-forward`:

```bash
kubectl -n argocd port-forward svc/argocd-server 8080:443
# https://localhost:8080
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
# http://localhost:3000 — password from the grafana-admin secret (see Secrets)
```

## On-demand components

The lab runs on a single WSL2 node (6 Gi RAM after the `.wslconfig` cap, 16 Gi on the host):
resource-hungry components are hibernated and only woken up through a PR.

| Component | Default state | Wake-up |
|-----------|---------------|---------|
| Ollama | `replicaCount: 0` — 0 pod, ~0 RAM, model kept in the PVC (no re-download) | [`apps/ai/values.yaml`](apps/ai/values.yaml): `replicaCount: 1`, then PR |
| Loki | Application parked in [`cluster/argocd/apps-disabled/`](cluster/argocd/apps-disabled) — no log collector or Grafana datasource configured yet | `git mv cluster/argocd/apps-disabled/loki.yaml cluster/argocd/apps/`, after adding a collector, then PR |
| Falco | Application parked in [`cluster/argocd/apps-disabled/`](cluster/argocd/apps-disabled) (outside the app-of-apps path → DaemonSet pruned, eBPF driver unloaded, ~500m idle CPU saved) | `git mv cluster/argocd/apps-disabled/falco.yaml cluster/argocd/apps/`, then PR |
| ApplicationSet controller (ArgoCD) | `replicas: 0` — no ApplicationSet in use (App of Apps pattern) | not needed as is |

The `cluster/argocd/apps-disabled/` directory is not watched by the app-of-apps: it is the
GitOps-native "powered off" mode for a stateless component. For a component with a volume
(Ollama), prefer `replicaCount: 0`, which preserves the data.

Structural optimizations already in place: Trivy scan jobs and operator bounded
(`trivy.resources` + root `resources`), concurrency 2, dex disabled (no SSO), Kyverno
background controller disabled, ArgoCD controller capped at 1 Gi. Cluster limits
remain overcommitted (~133% of node RAM): everything cannot burst at once — an accepted
choice for a single-node lab.

## Secrets

The repository is public: **no plaintext secrets**, everything goes through Sealed Secrets
(`secrets/`, deployed by the [`secrets`](cluster/argocd/apps/secrets.yaml) Application).
Default *strict* scope: a sealed secret can only be decrypted for the same name/namespace
pair, and only by this cluster.

Sealing a new secret:

```bash
# The controller must be reachable (fetches its certificate):
kubeseal --fetch-cert > sealing-cert.pem

echo -n 'value' | kubeseal --raw --from-file=/dev/stdin --cert sealing-cert.pem \
  --namespace <ns> --name <secret-name>

# Or seal a whole Secret:
kubectl create secret generic <name> --from-literal=<key>=<value> -n <ns> --dry-run=client -o yaml \
  | kubeseal --cert sealing-cert.pem --format yaml > secrets/<name>.yaml
```

Concrete example: Grafana admin credentials ([`secrets/grafana-admin.yaml`](secrets/grafana-admin.yaml)),
consumed by the chart through `grafana.admin.existingSecret`. To retrieve the password:

```bash
kubectl get secret -n monitoring grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d
```

Back up the Sealed Secrets controller key pair (the only key able to decrypt every
SealedSecret in this repository; if lost, they are unrecoverable):

```bash
scripts/backup-sealed-secrets.sh ~/sealed-secrets-backup
# Writes a 0600 YAML containing private keys: keep it offline and encrypted,
# never commit it or copy it into this repository.
```

To restore on a fresh cluster, apply the backup Secret in `kube-system` and restart the
controller (`kubectl -n kube-system rollout restart deployment sealed-secrets-controller`).

## Kyverno policies

| Policy | Severity | Mode |
|--------|----------|------|
| `disallow-latest-tag` | medium | Audit |
| `disallow-privileged-containers` | high | Audit |
| `require-resource-limits` | medium | Audit |

The three ClusterPolicies are deployed by the [`policies`](cluster/argocd/apps/policies.yaml)
Application (sync-wave 1, after Kyverno) and cover `containers`, `initContainers` and
`ephemeralContainers`. They apply cluster-wide with no namespace exclusions.

> **Note**: all three policies are in **Audit** mode (report only, no blocking).
> Violations are only visible in PolicyReports; moving to `Enforce` should come with an
> alert collector (see roadmap). `features.forceFailurePolicyIgnore` stays `false`:
> webhooks remain fail-closed and must not be patched to `Ignore` by hand. The Kyverno
> background controller is disabled because only validation policies are used.

## Git workflow

- `develop`: integration, tracked by ArgoCD. `main`: tagged releases (`v0.1.0` → `v0.4.0`).
- Branches: `<type>/<name-in-kebab-case>` with `feat`, `fix`, `docs`, `chore`, `hotfix`, `refactor`, `test`.
- Commits: [Conventional Commits](https://www.conventionalcommits.org/), for example `feat(monitoring): add loki datasource`.
- `main` and `develop` are protected by rulesets: pull request required and `lint` check (branch name + commit format); linear history on `main`.
- A release is a `develop` → `main` PR merged with **squash**; see [ADR 0005](docs/adr/0005-release-strategy-squash-to-main.md). The weekly `auto-release` workflow opens that PR when `develop` is ahead. Set an optional `RELEASE_TOKEN` fine-grained PAT (pull requests: write) so the PR triggers the `lint` workflow; PRs created with `GITHUB_TOKEN` do not trigger workflows.
- CI `validate` runs on every PR: Helm template render, kubeconform, `kyverno test`, `shellcheck`, gitleaks.
- `main` and `develop` have identical trees at release time (`git diff main develop` must be empty before a release).

## Known limitations

Chosen and documented in [`docs/adr/`](docs/adr/README.md):

- Loki in SingleBinary mode without caches (limited memory): [ADR 0002](docs/adr/0002-loki-single-binary-no-cache.md).
- Kyverno reports an upstream `OutOfSync`, ignored in ArgoCD: [ADR 0003](docs/adr/0003-kyverno-ignore-differences-crd.md).
- `node-exporter` disabled, incompatible with WSL2: [ADR 0004](docs/adr/0004-node-exporter-disabled-wsl2.md).
- Release strategy and `main`/`develop` divergence: [ADR 0005](docs/adr/0005-release-strategy-squash-to-main.md).
- Loki is hibernated until a log collector is deployed; no Ingress controller (use `port-forward`); Falco is disabled by default.

## Roadmap

- [ ] Log collector (Grafana Alloy) + Loki datasource, then wake Loki and disable the canary explicitly.
- [ ] Open WebUI in front of Ollama (requires Ollama awake).
- [ ] k8sgpt plugged into Ollama to analyze cluster errors (requires Ollama awake).
- [ ] Alert collector for Kyverno PolicyReports before moving policies to Enforce.
