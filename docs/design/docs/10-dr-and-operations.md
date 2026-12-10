# 10 — DR & Operations (targets for Acme, to be measured)

| Component | Target RTO | Target RPO | Mechanism |
|---|---|---|---|
| EKS cluster | 1 h | 0 (stateless, GitOps) | `make rebuild`: Terraform → Argo CD bootstrap → everything re-syncs |
| PostgreSQL | 1 h | 5 min | point-in-time restore to a **new** instance, validate, update one secret value, rollout restart, `terraform import` |
| Kafka | 1 h | minutes | recreate via Terraform, topics re-created from Strimzi CRs, consumers resume from committed offsets or reset |
| Images | 15 min | last push | ECR cross-region replica; registry host in a single overlay variable |
| Terraform state | — | — | versioned bucket + cross-region replication |
| Git | — | — | scheduled mirror of repos to a second location |

Bring-up / recovery order: VPC → EKS → add-ons → LB controller/mesh → Argo CD → ESO → teams → workloads.

## Runbooks to write

1. Cluster rebuild from zero (timed; record actual RTO in the README).
2. Database PITR and cut-over.
3. EKS minor upgrade (readiness checklist, dev → prod).
4. Rotate a leaked secret end to end.

## Day-2 automation

Renovate for chart/image/provider bumps, weekly node AMI refresh (Auto Mode handles it), cost report,
and drift detection (scheduled `terraform plan`, alert on changes).
