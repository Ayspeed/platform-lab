# 0004 — node-exporter disabled under WSL2

- **Status**: accepted
- **Date**: 2026-07-13

## Context

The cluster runs on WSL2. The `node-exporter` pod from kube-prometheus-stack fails at startup
(`CreateContainerError`): `path "/" is mounted on "/" but it is not a shared or slave mount`.
The WSL2 `/` mount is not compatible with the propagated `hostRoot` requested by the chart.

## Decision

`nodeExporter.enabled: false` in `apps/monitoring/values.yaml`, with a comment pointing to this ADR.

## Rejected alternatives

- **Remount `/` as `rshared` in WSL2**: host-system modification, fragile and not reproducible from the repository.
- **Drop the `hostRoot` mount**: incomplete or inaccurate disk metrics.

## Consequences

- No node system metrics (host CPU, memory, disk) in Prometheus; only Kubernetes metrics (kube-state-metrics, kubelet/cAdvisor) remain available.
- On a non-WSL2 cluster this decision does not apply: re-enable the component.
