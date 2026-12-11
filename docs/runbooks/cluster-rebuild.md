# Cluster rebuild

The cluster holds no state that is not in Git or AWS: manifests come from Argo CD, secrets from
Secrets Manager, data from RDS and MSK, logs from S3. Rebuilding is therefore a routine operation.

## Measured (local, 2026-12-11)

| Phase | Time |
|---|---|
| `make rebuild`: Floci, 95 resources across 6 Terraform states, k3d cluster | 250 s |
| `make ci-verify`: 15 checks including a no-drift plan per stack | 21 s |
| `make bootstrap`: Argo CD from the same chart and values it later self-manages | 74 s |
| Argo CD sync waves until all 16 Applications are Healthy (images pulled cold) | 402 s |
| **Total, until the first write through the ingress gateway succeeds** | **747 s (12.5 min)** |

Rebuild restores **infrastructure and configuration**, not data: the emulator starts empty. Data recovery
is [db-restore](db-restore.md) (RDS point-in-time restore) and Kafka retention.

## Local (Floci + k3d)

```bash
# acme-infrastructure
make rebuild            # destroy cluster + Floci state, re-apply all stacks, recreate k3d (timed)
# acme-platform
make bootstrap && make wait
```

## AWS

1. Confirm the old cluster is really gone or cordoned; note the time (RTO clock starts).
2. `make apply STACK=envs/<env>/platform`: recreates EKS with the same name, access entries and encryption.
3. `make apply STACK=envs/<env>/apps`: re-creates Pod Identity associations for the new cluster.
4. `aws eks update-kubeconfig --name acme-<env>`, then in acme-platform `CONTEXT=<ctx> make bootstrap && make wait`.
   On EKS the bootstrap secret step is skipped; controllers use Pod Identity.
5. Check: `make status` all Synced/Healthy; Grafana golden-signals dashboard shows traffic; `item.created`
   consumer lag returns to ~0.
6. Record the elapsed time in the DR log.

## Pitfalls

- **A retrying sync keeps its original revision.** If a sync fails and you merge a fix, Argo CD keeps
  retrying the *old* commit until the retry budget runs out. Terminate the operation and let auto-sync
  start again from `main`:
  `kubectl -n argocd patch application <app> --type merge -p '{"status":{"operationState":{"phase":"Terminating"}}}'`
  (or `argocd app terminate-op <app>`).

- Argo CD sync waves wait for Health. A wave stuck `Progressing` is usually a CRD race. Run `argocd app sync <app> --retry-limit 5`.
- Kyverno denies pods whose image signature cannot be verified. If Rekor or GHCR is unreachable, tenant pods stay pending until it is back. Do not disable the policy; fix the reachability.
