# acme-infrastructure

Tier 1 of the **Acme reference platform**: a DevOps portfolio project that builds a multi-account AWS
platform with Terraform, keyless CI, three-tier GitOps on Kubernetes, Istio, observability and a timed
DR rebuild. Acme Sensors is a fictional company; everything is built from public patterns.

It runs for **$0** against the [Floci](https://github.com/floci-io/floci) AWS emulator plus a local k3d
cluster, and the same Terraform targets real AWS with `TARGET=aws`.

## The repositories

| Repo | Tier | Role |
|---|---|---|
| [acme-terraform-modules](https://github.com/yashpatilofficial/acme-terraform-modules) | 1 (library) | Versioned modules: vpc, eks, rds-postgres, kafka, ecr, github-oidc-role, app-service |
| **acme-infrastructure** (this repo) | 1 | Accounts, layered environment stacks, local cluster, DR drill |
| [acme-platform](https://github.com/yashpatilofficial/acme-platform) | 2 | Argo CD app-of-apps: Istio, External Secrets, Kyverno, Prometheus, Loki, Grafana, tenants |
| [acme-deployments](https://github.com/yashpatilofficial/acme-deployments) | 3 | Workload manifests per environment, canary weights, image promotion |
| [acme-app](https://github.com/yashpatilofficial/acme-app) | app | Two small Go services (`acme-api`, `acme-worker`), multi-arch signed images |
| [acme-gha-workflows](https://github.com/yashpatilofficial/acme-gha-workflows) | CI | Reusable GitHub Actions workflows used by all of the above |

## Layout

```
bootstrap/              remote-state bucket (local state; rebuilt on demand)
accounts/management/    AWS Organization, OUs, SCPs (region allow-list, protect audit services)
accounts/shared/        central ECR (ABAC cross-account pull), artifacts bucket, CI publisher role (AWS only)
envs/dev/platform/      VPC (3 tiers, net-tier tags), EKS, PostgreSQL, MSK Serverless, KMS
envs/dev/apps/          per-service DB + role, Kafka topics, runtime secrets, workload IAM roles
envs/dev/alarms/        CloudWatch alarms -> SNS
common/common.tf        target switch (floci|aws) shared by every stack via symlink
backends/, targets/     backend and variable files per target
scripts/                k3d cluster, post-apply verification
docs/design/            full target design, plus as-built diagrams and the differences between the two
docs/adr/, docs/runbooks/
```

### Why layered state

`platform`, `apps` and `alarms` have separate state and a separate blast radius. The `apps` and `alarms`
stacks find the platform's resources **by tags** (`project`, `env`, `stack`, `net-tier`) through data
sources and the Resource Groups Tagging API, never through `terraform_remote_state`. A team can change
its service without being able to touch, or even read, the platform state.

### Three accounts on one laptop

On Floci the access key *is* the account ID, so `111111111111` (management), `222222222222` (shared) and
`333333333333` (dev) behave as separate accounts. On AWS the same providers assume `acme-terraform` in
each account instead.

## Run it

Requirements: Docker (8 GB+), Terraform >= 1.10, AWS CLI v2, k3d, kubectl, jq.

```bash
make up          # Floci + state bucket + all stacks + k3d cluster (about 5 minutes)
make ci-verify   # 14 checks: org/SCP, ECR, tagged subnets, Postgres, EKS, secrets, alarms, zero drift
```

State survives Docker restarts: Floci runs in `persistent` mode on the `acme-floci-data` volume,
Postgres and Kafka keep their data volumes, and Prometheus has its own volume in the cluster. Only
`make down` / `make rebuild` wipe it (about 10 GB on disk in total, 7 GB of it the cluster's images).

Then bootstrap GitOps from [acme-platform](https://github.com/yashpatilofficial/acme-platform)
(`make bootstrap`); Argo CD takes over from there.

| Target | Command |
|---|---|
| plan / apply one stack | `make plan STACK=envs/dev/apps` / `make apply STACK=envs/dev/apps` |
| everything | `make apply-all` / `make destroy-all` |
| after a Docker restart | `make resume`: Floci, Kafka and k3d come back with their data in seconds |
| DR drill | `make rebuild` (destroys and recreates the whole environment, timed) |
| real AWS | `make apply-all TARGET=aws` after filling `targets/aws.tfvars` and `backends/aws.hcl` |

## Verified results (local, 2026-12-11)

| Check | Result | How |
|---|---|---|
| Infrastructure | 95 resources in 3 simulated accounts; 15 checks pass; zero drift on re-plan | `make ci-verify` |
| GitOps | 16 Argo CD Applications Synced and Healthy, nothing applied by hand after bootstrap | `make status` in acme-platform |
| Event flow | `POST /items` → Postgres → `item.created` → worker → audit row; malformed event → `item.dlq` with reason headers | curl through the Istio gateway, `psql`, `rpk` |
| Supply chain | in-cluster admission denies `:latest`, other registries and unverifiable signatures; admits the cosign-signed build | `kubectl run --dry-run=server` in the tenant namespace |
| Mesh | outside the mesh: connection refused (STRICT mTLS); in the mesh but not the gateway: `403 RBAC: access denied`; gateway: `200` | probe pods in throwaway namespaces |
| Canary | bot PR from a new signed build; measured 361/39 of 400 requests stable/canary (configured 90/10); `git revert` back to 100% stable in 86 s; promote in 102 s; 0 5xx throughout | gateway metrics and curl |
| **DR rebuild** | **747 s** from nothing to the first write through the gateway, no manual steps | [cluster-rebuild runbook](docs/runbooks/cluster-rebuild.md) |
| Confidentiality | every commit in all six repos authored by the personal noreply identity; denylist and ID scan clean | local pre-commit hook + history audit |

## CI

Every pull request runs `fmt`, `validate`, `tflint` and `checkov`, then **applies all five stacks to Floci
inside the GitHub runner**, runs `scripts/verify.sh` (including a zero-drift second plan for every stack)
and destroys. No cloud credentials exist anywhere in CI.

## Decisions

See [docs/adr](docs/adr). The local-emulation trade-offs are in
[ADR-0009](docs/adr/0009-floci-and-k3d.md).
