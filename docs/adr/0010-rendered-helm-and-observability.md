# ADR-0010: Argo CD-rendered Helm charts and observability as code

- Status: accepted (revised 2026-12-11)
- Date: 2026-12-11

## Context

Cluster add-ons ship as Helm charts. Two ways to keep them in Git were considered:

1. Render every chart with `helm template` and commit the output, so upgrades are line-by-line diffs.
2. Let Argo CD render the pinned chart with values from Git.

Option 1 was built first. It put several megabytes of upstream vendor text in the repository, including
example account IDs and strings that the repository's confidentiality pre-commit check (rightly) flags.
Weakening that check for generated files was rejected.

Dashboards edited in a UI are lost on rebuild, so they must live in Git too.

## Decision

- Each chart-based add-on is an Argo CD **multi-source Application**: the chart at a pinned version, plus
  `values/<addon>.yaml` from `acme-platform` (`$values` ref). Istio's charts come from its OCI registry
  through a declared Helm repository.
- `scripts/template.sh` renders exactly what Argo CD will (same chart, version, release name and values) into
  a scratch directory. CI schema-checks that output on every PR, and bootstrap uses it to install Argo CD,
  which then manages itself. Nothing rendered is committed.
- Renovate's Argo CD manager proposes chart version bumps.
- Observability: kube-prometheus-stack, Loki (single binary on S3) and Alloy. The SLO for acme-api (99.5%
  availability) has multi-window burn-rate alerts, and dashboards are ConfigMaps provisioned by the Grafana sidecar.

## Consequences

- No vendor text in Git, and the confidentiality check stays strict.
- A chart bump is a one-line diff. Its full effect is seen with `scripts/template.sh` before merge or
  `argocd app diff` before sync, not in the PR diff itself.
- Cluster syncs depend on the chart registries being reachable.
