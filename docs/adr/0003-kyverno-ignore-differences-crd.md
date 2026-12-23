# 0003 — Kyverno: ignore CRD diffs in ArgoCD

- **Status**: accepted
- **Date**: 2026-07-13

## Context

After every deployment, the `kyverno-migrate-resources` job modifies Kyverno's CRDs.
ArgoCD sees a permanent drift there and reports the `kyverno` application as `OutOfSync`,
even though it is healthy.
Known upstream issue: [kyverno/kyverno#9282](https://github.com/kyverno/kyverno/issues/9282).
Also, CRD annotations exceed the 262144-byte limit of client-side apply.

## Decision

In `cluster/argocd/apps/kyverno.yaml`:

- `ignoreDifferences` on `/spec` of every `CustomResourceDefinition` (`apiextensions.k8s.io`);
- `ServerSideApply=true` in `syncOptions`.

`ServerSideApply=true` is also enabled for the `trivy` application (large CRDs).

## Rejected alternatives

- **Remove the migration job**: it is part of the chart; removing it would be a de facto fork.
- **Leave the application `OutOfSync`**: a permanent red state hides real drift.

## Consequences

- An actual change to a CRD `/spec` is no longer detected by ArgoCD: Kyverno upgrades must be checked manually.
- If the fix lands upstream, remove `ignoreDifferences` and mark this ADR as `superseded`.
