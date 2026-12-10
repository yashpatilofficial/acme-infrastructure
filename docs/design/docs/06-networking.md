# 06 — Networking

## VPC (per env, 3 AZs, e.g. dev `10.20.0.0/16`)

| Tier (`net-tier`) | Used by |
|---|---|
| public | ALB, NAT (single NAT in dev) |
| private | EKS nodes, Lambdas, model endpoint ENIs |
| data | RDS, Client VPN association |
| streaming | Kafka |
| transit | Transit Gateway attachment, internal NLB |

Flow logs → S3. VPC endpoints for S3, ECR, STS and CloudWatch reduce NAT cost.

## Ingress

- Public: CloudFront (SPA, OAC to S3) and ALB + WAFv2 managed rule groups → Istio ingress gateway (TargetGroupBinding).
- Private/partner (demo): an internal NLB with static private IPs in the transit subnets → ALB → gateway,
  reachable from a "partner" VPC through Transit Gateway. This simulates hybrid connectivity without on-prem hardware.

## Private access

| Who | How |
|---|---|
| Engineers | Client VPN with SAML (IAM Identity Center), split tunnel |
| CI | self-hosted runner in the VPC (default) or a mutual-cert Client VPN per job |
| Cross-account telemetry | PrivateLink: Loki behind NLB + endpoint service in `shared`; interface endpoints in workloads; private hosted zone resolves `loki.obs.internal` |

## Sizing notes

Give EKS its own generously sized subnets (pods use VPC IPs) and watch free-IP metrics. Use AZ IDs,
not names, when aligning cross-account PrivateLink endpoints.
