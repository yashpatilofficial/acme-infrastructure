# 03 — Terraform Architecture

## 3.1 Module library

Local modules in `modules/`, released with git tags (`modules/eks/v1.2.0`) and consumed by `?ref=`.
Wrap well-known community modules (`terraform-aws-modules/*`) and add Acme defaults.

| Module | Encapsulates |
|---|---|
| `vpc` | 3 AZs, tiered subnets (public, private, data, streaming, transit), flow logs to S3, optional TGW attachment |
| `eks` | EKS Auto Mode, KMS secrets encryption, access entries, pod identity / IRSA roles for core controllers |
| `rds-postgres` | RDS or Aurora Serverless v2, generated password → Secrets Manager, optional IAM DB auth |
| `kafka` | MSK Serverless (IAM auth), bootstrap brokers → Secrets Manager |
| `client-vpn` | SAML (engineers) or mutual-cert (CI) Client VPN |
| `observability-hub` / `-spoke` | AMP, Loki behind NLB + endpoint service, cross-account roles / interface endpoints + pod roles |
| `github-oidc-role` | IAM role trusted only by `repo:<owner>/<repo>:*` |
| `ecr-central` | repos, ABAC pull policy, replication |
| `app-service` | everything one microservice needs: pod role, DB + role (PostgreSQL provider), secrets, S3 prefix |

Module rules: opt-in features default to off (`enable_x = false` or `null` objects), so one version can be
pinned in every env; `create_before_destroy` / `prevent_destroy` where replacement would cause an outage;
quality gates are `fmt`, `validate`, `tflint`, `checkov`, and a reviewed plan.

## 3.2 Environment layout & layered state

```
infrastructure/envs/dev/
  backend.hcl
  platform/   # vpc, eks, kafka, rds, vpn, observability-spoke
  apps/       # app-service modules, DMS demo, CI roles
  alarms/     # CloudWatch alarms that need everything else
```
Each folder has its own state key, so plans stay fast, blast radius stays small and jobs can run in parallel.

## 3.3 Tag-based discovery between stacks

```hcl
data "aws_vpc" "this"     { tags = { env = var.env } }
data "aws_subnets" "data" {
  filter { name = "vpc-id" values = [data.aws_vpc.this.id] }
  tags = { net-tier = "data" }
}
data "aws_eks_cluster" "this" { name = "acme-${var.env}" }
```
Trade-off vs `terraform_remote_state`: no state-read permissions or output contracts between stacks;
the cost is that tags become an API that must stay stable. ADR-002 documents the choice.

## 3.4 Bootstrap

`bootstrap/backend.sh <region> <env>`: S3 state bucket (versioned, encrypted, public-access-blocked,
native S3 locking), GitHub OIDC provider, and a role trusted only by the infrastructure repo. Output →
`backend.hcl` + GitHub secret. After that, every change goes PR → plan → merge → apply.
