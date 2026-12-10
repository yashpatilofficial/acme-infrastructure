# ADR-0006: Pull-based image promotion

- Status: accepted
- Date: 2026-12-11

## Context

Push-based promotion (app CI writes to the deployments repo) needs a cross-repo token with write access.

## Decision

- `acme-deployments` polls GHCR, verifies the cosign signature and identity, and opens a canary PR with its
  own `GITHUB_TOKEN`. It dispatches CI on the branch because token-created PRs do not trigger workflows.
- Every rollout step (`canary`, `weight`, `promote`, `abort`) is a commit; rollback is `git revert`.

## Consequences

Up to 30 minutes between publish and PR. Acceptable for dev; production would gate on an approval.
