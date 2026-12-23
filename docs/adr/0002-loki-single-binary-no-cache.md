# 0002 — Loki in SingleBinary mode, caches disabled

- **Status**: accepted
- **Date**: 2026-07-13

## Context

The Loki v6 chart requires an explicit configuration: `schemaConfig`, and in `SingleBinary`
mode the `read`, `write` and `backend` replicas must be set to 0, otherwise chart validation
fails ("both single binary and simple scalable targets have replicas").
The lab runs on a single WSL2 machine: the `chunks-cache` pod stayed in `Pending`
for lack of memory.

## Decision

- `deploymentMode: SingleBinary`, `filesystem` storage, `tsdb` / `v13` schema.
- `read`, `write`, `backend` at 0 replicas.
- `chunksCache` and `resultsCache` disabled.

## Rejected alternatives

- **Simple Scalable**: designed for object storage and multiple nodes, oversized for a single-node lab.
- **Keep the caches**: unavailable for lack of memory on the host machine.

## Consequences

- No high availability or scalability for Loki; acceptable for a lab.
- Query performance is reduced without cache.
- No log collector is deployed yet: Loki is ready but receives nothing (see the README roadmap).
