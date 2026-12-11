# ADR-0006: Pull-based image promotion

- Status: accepted
- Date: 2026-12-11

## Context

Push-based promotion (app CI writes to the deployments repo) needs a cross-repo token with write access.

## Decision

- `acme-deployments` polls GHCR, verifies the cosign signature and identity, and opens a canary PR with its
  own `GITHUB_TOKEN`.
- GitHub holds CI on that bot PR until the owner approves the run. A run dispatched on the branch would not
  count toward branch protection (checked on a real release: the PR stayed blocked), so approving the held
  run is the human gate before a canary merges.
- Every rollout step (`canary`, `weight`, `promote`, `abort`) is a commit; rollback is `git revert`.

## Consequences

Up to 30 minutes between publish and PR, and one approval click per release. Acceptable for dev; production
would add a required reviewer and an environment approval.
