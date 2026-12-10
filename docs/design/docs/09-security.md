# 09 — Security Architecture

| Layer | Control |
|---|---|
| Organization | SCP region allow-list, org CloudTrail, Config, GuardDuty, Security Hub |
| Human identity | IAM Identity Center → EKS access entries (Admin/Edit/View); no IAM users |
| CI identity | GitHub OIDC, one role per repo, prod behind environment approvals |
| Workload identity | EKS Pod Identity / IRSA per service, least-privilege policies (specific topics, prefixes, secrets) |
| Secrets | Secrets Manager source of truth; Terraform-generated vs human-entered secrets kept in separate path prefixes; ESO projects into k8s |
| Network | private EKS API and DBs, Kafka IAM auth, Istio STRICT mTLS + AuthorizationPolicy, WAFv2 at every edge, PrivateLink |
| Data | KMS everywhere, S3 block public access + versioning, encrypted StorageClasses |
| Supply chain | private ECR only (Kyverno allow-list), mirrored upstream images, multi-arch builds, Trivy scan, cosign sign + verify, SBOM |
| Code | SAST (CodeQL/Semgrep), dependency review, checkov/tflint on Terraform |
| Runtime | GuardDuty EKS runtime monitoring |

A threat model (STRIDE over the request path in [01](01-system-overview.md)) lives in `docs/adr/`.
