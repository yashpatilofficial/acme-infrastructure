# ADR-0010: Rendered Helm charts and observability as code

- Status: accepted
- Date: 2026-12-11

## Context

Helm releases installed by a controller hide upgrade diffs. Dashboards edited in a UI are lost on rebuild.

## Decision

- Charts are pinned in `acme-platform/charts.env` and rendered to plain manifests; Argo CD applies Kustomize only.
  CI fails if rendered output drifts from the values.
- kube-prometheus-stack, Loki (single binary on S3) and Alloy. SLO (99.5% availability for acme-api) with
  multi-window burn-rate alerts, and dashboards provisioned from ConfigMaps.

## Consequences

Large generated files in Git. Reviewers read `values/` and `charts.env` diffs; rendered files are skimmed.
