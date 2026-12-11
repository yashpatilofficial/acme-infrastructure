# ADR-0009: Floci for AWS APIs, k3d for the Kubernetes data plane

- Status: accepted
- Date: 2026-12-10

## Context

The platform must be buildable and testable for $0, in CI and on a laptop, while staying a faithful
AWS design. [Floci](https://github.com/floci-io/floci) emulates the AWS APIs we use and runs RDS
PostgreSQL, MSK (Redpanda) and EKS (k3s) as real containers.

A spike (milestone 0) found:

| Check | Result |
|---|---|
| S3, DynamoDB, VPC, IAM, KMS, Secrets Manager, ECR, Organizations, tagging API | work through the standard `hashicorp/aws` provider |
| RDS PostgreSQL | real Postgres; parameter groups are honoured (`rds.force_ssl=1` rejects plaintext) |
| MSK Serverless | real Redpanda broker; internal listener advertises the container name |
| Floci EKS on the default bridge | real k3s, API reachable, but Kafka's advertised name is not resolvable from pods |
| Floci EKS on a custom Docker network (needed for name resolution) | k3s node crash-loops (`failed to find interface with specified node ip`) |
| k3d cluster on the same custom network | pods resolve and reach `floci:4566`, the RDS proxy and the Kafka broker by name |

## Decision

- Run Floci on a dedicated Docker network `acme`, with `FLOCI_SERVICES_EKS_MOCK=true`.
- Terraform still creates the EKS cluster (control-plane API record, access config, encryption), so the
  same code targets real EKS unchanged.
- A k3d cluster on the `acme` network is the local data plane (`scripts/cluster-up.sh`).
- Endpoints that differ between "host" and "pod" are explicit variables (`floci_hosts`) instead of hidden hacks.

## Consequences

- Pod Identity associations are skipped locally (`eks_cluster_name = null` on Floci); External Secrets
  uses emulator credentials from a bootstrap-created Kubernetes secret instead.
- Security groups and routing are not enforced by Floci; network isolation is verified in-cluster
  (Istio `AuthorizationPolicy`) and documented as AWS-only behaviour.
- Floci runs in `persistent` mode. On shutdown it removes its Kafka (Redpanda) container and never
  recreates it, so `make resume` recreates it from a saved definition on the kept data volume.
  Floci reports the database address as a container IP that changes after a restart, so the master
  secret uses the stable name `floci` there.
- The k3d node's IP can change after a Docker restart, which makes k3s's network policy controller exit
  on every start. It is disabled (`--disable-network-policy`); Istio enforces workload access. Argo CD's
  chart NetworkPolicies are therefore not enforced locally (they are on EKS with a policy-capable CNI).
- Moving to real AWS: `TARGET=aws`, fill `targets/aws.tfvars` and `backends/aws.hcl`, and replace
  `cluster-up` with `aws eks update-kubeconfig`.
