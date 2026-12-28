# Architecture

`platform-lab` is a single-node **K3s** cluster (v1.36, on WSL2) managed by **ArgoCD**
through the App of Apps pattern. Git (`develop`) is the only source of truth:
ArgoCD renders the pinned Helm charts with the values from this repository and
reconciles the cluster continuously.

## Overview

```mermaid
flowchart LR
  dev[Developer] -->|PR / merge develop| github[GitHub: Ayspeed/platform-lab]
  github -->|app-of-apps watch| argo[ArgoCD]

  subgraph k3s["K3s node (WSL2, 6 GiB RAM)"]
    argo -->|syncs Applications| child[Applications]
    child -->|Helm chart + values| workloads[Platform workloads]
    child -->|plain manifests| manifests[Demo app / PKI / Policies]

    workloads --> argocd[argo-cd]
    workloads --> cert[cert-manager]
    workloads --> sealed[Sealed Secrets]
    workloads --> kyverno[Kyverno]
    workloads --> monitoring[kube-prometheus-stack]
    workloads --> ollama[Ollama]

    manifests --> policies[Kyverno ClusterPolicies]
    manifests --> pki[cert-manager PKI manifests]
    manifests --> demo[demo-app]

    monitoring --> prometheus[Prometheus]
    monitoring --> grafana[Grafana]
    monitoring --> ksm[kube-state-metrics]

    sealed -->|decrypts| secret[Secret grafana-admin]
    secret --> grafana
    prometheus -->|scrapes| workloads
    grafana -->|queries| prometheus
  end

  gitops[apps-disabled/: Falco, Loki, Trivy] -.->|move back + PR to enable| github
```

## GitOps flow

1. A change is made in a branch `<type>/<kebab-case>`, goes through a PR and the
   `lint` + `validate` CI checks, then is merged to `develop`.
2. ArgoCD `app-of-apps` watches `cluster/argocd/apps/` on `develop`.
3. Each file in `cluster/argocd/apps/` is an ArgoCD `Application` that points to a
   chart + its `values.yaml` (or to a plain manifest directory).
4. ArgoCD renders the chart (`helm template`) and applies the resources with
   `prune: true` and `selfHeal: true`.

There is no Helm release secret: ArgoCD owns the rendered manifests. Components
that are disabled live in `cluster/argocd/apps-disabled/` (a directory the
app-of-apps does not watch), so "powering a component off" is a Git change.

## Components

| Application | Source | Namespace | Notes |
|---|---|---|---|
| `argocd` | Helm `argo-cd` 10.20.0 | `argocd` | self-managed; dex/applicationset/notifications disabled |
| `cert-manager` | Helm `cert-manager` v1.17.4 | `cert-manager` | CRDs via `crds.enabled` |
| `cert-manager-pki` | `manifests/cert-manager/` | `cert-manager` | ClusterIssuers + CA Certificate |
| `sealed-secrets` | Helm `sealed-secrets` 2.22.0 | `kube-system` | decrypts SealedSecrets |
| `secrets` | `secrets/` | - | SealedSecrets (e.g. Grafana admin) |
| `kyverno` | Helm `kyverno` 3.9.2 | `kyverno` | admission + reports controllers only |
| `policies` | `policies/` | - | 3 ClusterPolicies in Audit mode |
| `monitoring` | Helm `kube-prometheus-stack` 68.5.0 | `monitoring` | Prometheus, Grafana, kube-state-metrics; Alertmanager and node-exporter disabled |
| `demo` | `demo/` | `demo` | nginx demo app (GitOps demo + Kyverno test target) |
| `ollama` | Helm `ollama` 1.96.0 | `ai` | `replicaCount: 0` (on-demand) |

Disabled Applications in `cluster/argocd/apps-disabled/`: `falco.yaml`, `loki.yaml`,
`trivy.yaml`. See [README](../README.md#on-demand-components).

## Secrets flow

```mermaid
sequenceDiagram
  participant Dev as Developer
  participant Repo as GitHub repo
  participant Argo as ArgoCD (secrets Application)
  participant Ctrl as Sealed Secrets controller
  participant Graf as Grafana

  Dev->>Repo: SealedSecret secrets/grafana-admin.yaml (kubeseal, ciphertext)
  Argo->>Repo: sync secrets/
  Argo->>Ctrl: apply SealedSecret
  Ctrl->>Ctrl: decrypt with controller key (kube-system)
  Ctrl->>Argo: create Secret monitoring/grafana-admin
  Graf->>Argo: env from Secret (existingSecret)
```

The controller private key never leaves the cluster; back it up with
`scripts/backup-sealed-secrets.sh` (see README). The sealed file in Git is safe
to publish.

## Observability

- **Prometheus** scrapes Kubernetes/ServiceMonitor targets and keeps 7 days of metrics.
- **Grafana** is provisioned by `kube-prometheus-stack`, with Prometheus as default
  datasource and the chart's default Kubernetes dashboards.
- **Loki** is parked in `apps-disabled/` until a log collector (for example Grafana
  Alloy) is added; the Loki values are kept ready.
- **Kyverno** policies run in Audit mode; violations are visible in PolicyReports.

There is no Ingress controller (K3s runs with Traefik disabled): UIs are reached
with `kubectl port-forward` (see [demo.md](demo.md)).

## Resource constraints

The lab targets a 6 GiB WSL2 VM. Consequences:

- Falco, Loki and Trivy are disabled by default; Ollama runs with `replicaCount: 0`.
- Alertmanager, Kyverno cleanup/background controllers and ArgoCD
  dex/applicationset/notifications are disabled.
- Trivy Operator remains in `apps-disabled/` and is woken only for vulnerability demos.
- Chart versions are pinned exactly; upgrades go through a PR.

## Repository layout

```text
cluster/argocd/       app-of-apps, one Application per component, apps-disabled/
apps/                 Helm values per component
manifests/            plain manifests (cert-manager PKI)
policies/             Kyverno ClusterPolicies
secrets/              SealedSecrets
demo/                 demo application (Deployment, Service, ConfigMap)
scripts/              lab.sh, smoke-test.sh, validate-helm.sh, backup-sealed-secrets.sh
tests/kyverno/        Kyverno CLI policy tests
docs/                 ADRs, architecture, demo runbook
```
