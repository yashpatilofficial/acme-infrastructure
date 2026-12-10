# 08 — Observability (hub-and-spoke over PrivateLink)

```
WORKLOAD account                                         SHARED account (hub)
 pods ─▶ Grafana Alloy (pod role)                         NLB + VPC endpoint service ─▶ Loki ─▶ S3 (lifecycle)
 interface endpoints: loki-svc, aps, sts  ══PrivateLink══▶
 Alloy remote_write (SigV4, assume hub write role) ══════▶ Amazon Managed Prometheus
                                                          Grafana (dashboards/alerts as code) ─▶ Loki, AMP, CloudWatch
```

Why: one Grafana/Loki/AMP for every account, no telemetry over the internet, and adding an account means
adding its ARN to the hub's allow-list.

## Dashboards & alerts as code

Jsonnet + Grafonnet, applied through the Grafana API (or the Grafana Terraform provider):
```
observability/src/{datasources,folders,dashboards,alerts,contact_points,policies}/
```
PR shows a diff against live Grafana; merge applies. Includes golden-signal dashboards per service,
cluster/mesh/Argo CD dashboards and a requests-vs-usage right-sizing dashboard.

## SLOs

`dashboard-api`: 99.5% of requests succeed, p95 < 300 ms. Multi-window burn-rate alerts route to
`critical` / `warning` contact points by label.

## Cost & cardinality

Drop high-cardinality labels in Alloy, set Loki retention and ingestion limits, use a WAL in Alloy to
ride out remote-write throttling.
