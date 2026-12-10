# PostgreSQL restore

Each service owns one database (`acme_api`, `acme_worker`) on the `acme-<env>` instance. Schemas are created by
goose migrations at service start, so a restored database must be at or behind the running code's version.

## Point-in-time restore (preferred)

1. Pick the timestamp just before the incident (logs in Loki: `{namespace="acme"} |= "migrate"` or the error).
2. Stop writers so nothing writes during the switch. Pause Argo CD auto-sync first, or self-heal undoes the scale-down:
   `argocd app set acme-services --sync-policy none`, then `kubectl -n acme scale deploy --all --replicas=0`.
3. `aws rds restore-db-instance-to-point-in-time --source-db-instance-identifier acme-<env> --target-db-instance-identifier acme-<env>-restore --restore-time <ts>`
4. Verify row counts on the restored instance, then swap: rename the old instance to `-broken`, the restored one to `acme-<env>`.
   The endpoint name stays the same, so secrets do not change.
5. `make apply STACK=envs/<env>/platform` to re-adopt settings (parameter group, alarms); expect no replacement.
6. Re-enable auto-sync. The worker resumes from committed Kafka offsets, and duplicate events are absorbed by `ON CONFLICT DO NOTHING`.

## Bad migration

Migrations are forward-only. Write a new migration that repairs the schema and ship it as a normal release.
Restore only when data was destroyed.
