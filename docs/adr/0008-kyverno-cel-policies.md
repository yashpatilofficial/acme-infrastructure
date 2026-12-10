# ADR-0008: Admission policy with Kyverno CEL policies

- Status: accepted
- Date: 2026-12-11

## Context

The cluster should only run what CI built, scanned and signed, with sane resource settings.

## Decision

- Kyverno 1.20 `ValidatingPolicy` / `ImageValidatingPolicy` (the legacy `ClusterPolicy` API is removed in 1.20).
- Tenant namespaces (`acme.io/tenant=true`): registry allow-list, no mutable tags, requests and memory
  limits, mesh injection, cosign keyless signature from the shared publish workflow.
- The same policies run in CI with the Kyverno CLI against rendered manifests.

## Consequences

Kyverno cannot match the GitHub source-repository claim yet, so the registry allow-list covers it;
the image updater checks it with cosign.
