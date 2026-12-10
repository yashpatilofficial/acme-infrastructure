# ADR-0007: Istio sidecar mesh with STRICT mTLS and default deny

- Status: accepted
- Date: 2026-12-11

## Context

Workload-to-workload trust should not depend on network position, and canaries need weighted routing.

## Decision

- Istio 1.30, sidecar mode, one istiod. Mesh-wide `PeerAuthentication` STRICT.
- Per tenant: `AuthorizationPolicy` default deny plus explicit allows (ingress gateway → acme-api).
- The admin port (9090: health and metrics) is PERMISSIVE and GET-only so kubelet and Prometheus can reach it.
- Canary via `DestinationRule` subsets and `VirtualService` weights.

## Consequences

Sidecars cost memory (requests trimmed to 40Mi). Ambient mode is the fallback if memory is short.
