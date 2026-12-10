# Secret rotation

| Secret | Source of truth | Rotation |
|---|---|---|
| Postgres master password | `random_password` in `rds-postgres` module → Secrets Manager `acme-<env>/master` | `terraform apply -replace=module.postgres.random_password.master` |
| Service DB passwords, `DATABASE_URL` | `app-service` module → `acme/<env>/<service>` | `terraform apply -replace='module.acme_api.random_password.db'` (per service) |
| Grafana admin | Kubernetes secret `monitoring/grafana-admin` (bootstrap) | delete the secret and re-run `make bootstrap` |
| Argo CD admin | `argocd-initial-admin-secret` | `argocd account update-password`, then delete the initial secret |

## Service credentials, step by step

1. `make apply STACK=envs/<env>/apps` with the `-replace` above. Postgres role and secret update in one apply.
2. External Secrets refreshes within `refreshInterval` (1h). To force it:
   `kubectl -n acme annotate externalsecret acme-api-env force-sync=$(date +%s) --overwrite`.
3. Restart to pick up env vars: `kubectl -n acme rollout restart deploy/acme-api`. Readiness gates traffic,
   so in-flight requests on old pods finish with the old password, which the role still accepts until the
   next connection.
4. Check `acme_http_requests_total{code=~"5.."}` stays flat.

## Suspected leak

Rotate first, investigate second. Also check CloudTrail for `GetSecretValue` on the affected ARN.
