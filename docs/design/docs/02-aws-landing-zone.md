# 02 — AWS Multi-Account Landing Zone

Based on the public **AWS multi-account strategy** / Control Tower guidance.

## Account layout (portfolio: 3 accounts, designed to grow)

```
Organization (management)  ── IAM Identity Center, SCPs, Organizations
├── Security OU   (future)  audit, log-archive
├── Shared OU
│   └── shared              central ECR, artifact S3, observability hub, Transit Gateway
└── Workloads OU
    └── dev                 EKS, RDS, Kafka, IoT Core   (staging / prod added by copying the env folder)
```

## Guardrails

- **SCP region allow-list** (primary + one DR region) on top of `FullAWSAccess`.
- CloudTrail org trail; AWS Config with a few managed rules (encrypted volumes, required tags).
- **IAM Identity Center** permission sets (`Admin`, `Developer`, `ReadOnly`) mapped to **EKS access
  entries** with `AmazonEKSClusterAdminPolicy` / `EditPolicy` / `ViewPolicy`. No IAM users, no `aws-auth`.
- GuardDuty + Security Hub enabled org-wide (delegated admin in `shared` for the portfolio).

## Central container registry (ABAC cross-account pull)

All images live in `shared`; workload accounts pull cross-account only if the calling role carries a tag.

```hcl
data "aws_iam_policy_document" "ecr_pull" {
  statement {
    principals {
      type        = "AWS"
      identifiers = [for id in var.workload_account_ids : "arn:aws:iam::${id}:root"]
    }
    actions = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/ecr-pull"
      values   = ["allowed"]
    }
  }
}
```
- Replication to the DR region via `aws_ecr_replication_configuration`.
- Third-party images (Argo CD, Istio, Alloy…) **mirrored** into `mirror/*` by a pipeline driven by a JSON
  list, so clusters never depend on public registries at runtime (rate limits, supply-chain control).

## Tagging

Provider `default_tags`: `project`, `env`, `owner`, `managed-by = terraform`, plus a semantic
`net-tier = public|private|data|streaming|transit` on subnets/SGs that Terraform and Kubernetes
use for discovery ([03](03-terraform-architecture.md), [05](05-kubernetes-platform-gitops.md)).
