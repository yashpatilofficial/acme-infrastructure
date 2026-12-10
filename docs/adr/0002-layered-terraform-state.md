# ADR-0002: Layered Terraform state with tag-based discovery

- Status: accepted
- Date: 2026-12-11

## Context

A single state for a whole environment makes every plan slow and every apply risky. Remote-state
outputs couple stacks to each other's internals.

## Decision

- Stacks per layer: `accounts/*`, `envs/<env>/platform`, `envs/<env>/apps`, `envs/<env>/alarms`.
- Stacks find each other with data sources on **tags** (`project`, `env`, `net-tier`) and well-known names
  (KMS alias, Secrets Manager paths), never `terraform_remote_state`.
- S3 backend with native lockfile (`use_lockfile`), one key per stack.

## Consequences

Discovery by tags needs tagging discipline (enforced by `base_tags` in `common/common.tf`). A stack can
be planned before its dependency exists and fail on lookups, which is the intended ordering signal.
