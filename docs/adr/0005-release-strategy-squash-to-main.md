# 0005 — Release strategy: squash merges to `main`

- **Status**: accepted
- **Date**: 2026-12-24

## Context

`main` and `develop` are protected by rulesets. `protect-main` requires a linear
history and status checks; `protect-develop` allows merge commits. After v0.4.0 was
released with a squash merge, `main` and `develop` diverged in graph terms
(`git rev-list --left-right --count main...develop` shows commits on both sides)
even though both trees are identical. A future release cannot be a merge commit on
`main`, and ad hoc merges would make the divergence and conflicts unpredictable.

## Decision

- `develop` is the integration branch: feature/fix PRs are merged into it with merge
  commits, preserving PR context.
- A release is a PR `develop` -> `main` merged with a **squash merge**, producing one
  conventional commit (`chore(release): vX.Y.Z`) on `main`, followed by an annotated
  tag on that commit.
- Before opening a release PR, verify the trees match: `git diff main develop` must be
  empty.
- Changes flow one way: `develop` -> `main`. Never merge `main` back into `develop` and
  do not cherry-pick commits from `main` into `develop`; forward-fix on `develop` and
  release again.

## Rejected alternatives

- **Merge commit on `main`**: blocked by the `required_linear_history` rule on
  `protect-main`.
- **Rebase merge**: rewrites the integration commits on `main` and duplicates their
  content with different SHAs; squash is the single release commit that matches the
  release tag.
- **Force-pushing `main` to `develop`**: destroys the release and tag lineage.

## Consequences

- `main` and `develop` intentionally have different histories; compare trees, not
  commit counts, to detect drift.
- Release PRs must be merged with `--squash`; a regular merge is rejected by the
  ruleset.
- Emergency fixes to a released version are done by fixing `develop`, cutting a new
  release, and if strictly necessary reverting on `main` with a new commit.
