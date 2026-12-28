# Architecture Decision Records

Structural technical decisions for the project, with context and rejected alternatives.
A superseded decision is never deleted: its status changes to `superseded` and points to
the new one.

| ADR | Title | Status | Date |
|-----|-------|--------|------|
| [0001](0001-github-source-of-truth.md) | GitHub as the GitOps source of truth | accepted | 2026-09 |
| [0002](0002-loki-single-binary-no-cache.md) | Loki in SingleBinary, caches disabled | accepted | 2026-07-13 |
| [0003](0003-kyverno-ignore-differences-crd.md) | Kyverno: ignore CRD diffs in ArgoCD | accepted | 2026-07-13 |
| [0004](0004-node-exporter-disabled-wsl2.md) | node-exporter disabled under WSL2 | accepted | 2026-07-13 |
| [0005](0005-release-strategy-squash-to-main.md) | Release strategy: squash merges to `main` | accepted | 2026-12-24 |
