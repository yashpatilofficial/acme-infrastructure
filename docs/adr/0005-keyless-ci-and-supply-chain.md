# ADR-0005: Keyless CI and signed images

- Status: accepted
- Date: 2026-12-11

## Context

Long-lived cloud keys and personal tokens in CI are the most common supply-chain foothold.

## Decision

- No stored cloud credentials: GitHub OIDC roles on AWS; Floci needs none.
- Images are built natively for amd64 and arm64, scanned by Trivy (fixable HIGH/CRITICAL fail), given a
  CycloneDX SBOM, and signed and attested keylessly with cosign. Tags are `<yyyymmdd>-<sha8>`, never `latest`.
- Third-party actions are pinned to commit SHAs; reusable workflows are consumed at `@v1`.

## Consequences

Keyless signing depends on the public Sigstore infrastructure (Fulcio, Rekor) being reachable.
