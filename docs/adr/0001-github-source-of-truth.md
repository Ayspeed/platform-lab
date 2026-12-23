# 0001 — GitHub as the GitOps source of truth

- **Status**: accepted
- **Date**: 2026-09 (recorded retrospectively)

## Context

The repository first lived on GitLab (`bc-devops/platform-lab`). Its last commit dates from
2026-07-13; the following work (CI, rulesets) happened on GitHub (`Ayspeed/platform-lab`),
whose history contains the GitLab one plus later commits. The ArgoCD manifests still pointed
to GitLab: the cluster followed a frozen copy and never saw changes pushed to GitHub.

## Decision

GitHub is the single source of truth. Every ArgoCD `Application` (and the `app-of-apps`)
points to `https://github.com/Ayspeed/platform-lab.git`, branch `develop`. The repository is
public, so no credentials are needed on the ArgoCD side.

## Rejected alternatives

- **Stay on GitLab**: the project is frozen there, and branch protections and CI are already configured on GitHub.
- **Bidirectional mirror**: two sources to keep in sync for no benefit on a personal repository.

## Consequences

- The repository is public: no plaintext secrets, everything goes through Sealed Secrets (`secrets/`).
- A repository migration must always include updating the ArgoCD `repoURL`s, otherwise sync silently continues against the old repository.
- The GitLab project should be archived to avoid confusion.
