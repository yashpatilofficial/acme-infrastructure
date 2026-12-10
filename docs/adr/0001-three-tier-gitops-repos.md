# ADR-0001: Three GitOps tiers in separate repositories

- Status: accepted
- Date: 2026-12-11

## Context

Infrastructure, cluster platform and workload releases change at very different rates and are owned by
different people. One repository would mix Terraform applies, add-on upgrades and image bumps in a single
review queue and a single blast radius.

## Decision

- `acme-infrastructure` (Terraform, AWS accounts and data stores), `acme-platform` (everything installed
  into the cluster once, plus tenant guardrails), `acme-deployments` (service manifests and image tags).
- Shared building blocks live apart: `acme-terraform-modules` (versioned modules) and
  `acme-gha-workflows` (reusable CI, pinned `@v1`). Application code lives in `acme-app`.
- Each tier only reads from the tier below (tags, Secrets Manager names, Argo `AppProject` scope).

## Consequences

Six repositories to keep consistent: mitigated by shared workflows and Renovate. Cross-repo changes
(new service) take three small PRs instead of one.
