# SLO burn: acme-api availability

SLO: 99.5% of requests are non-5xx over 30 days (error budget 0.5%).

| Alert | Meaning | Response |
|---|---|---|
| `AcmeApiErrorBudgetFastBurn` (14.4× for 1h and 5m) | about 2% of the monthly budget per hour; budget gone in ~2 days | page: act now |
| `AcmeApiErrorBudgetSlowBurn` (6× for 6h and 30m) | budget gone in ~5 days | ticket: same business day |

## Triage

1. **Recent change?** Check acme-deployments for a canary or promote in the last hour. If the errors come from
   the canary (dashboard *Traffic by version*), run `./scripts/release.sh abort` in a PR, or `git revert` the release commit.
2. **Dependency?** `acme_event_publish_failures_total` rising means Kafka. Readiness failing means Postgres
   (`/readyz` checks the pool). Check the RDS alarms in CloudWatch.
3. **Mesh?** 503 with `response_flags` UH/UF in gateway access logs (Loki: `{namespace="istio-ingress"}`)
   means no healthy upstream; check the pods and the outlier detection ejections.
4. **Capacity?** HPA at max (4) and CPU saturated: raise `maxReplicas` in the base via PR.

Afterwards, record the budget spent and the cause in the incident log.
