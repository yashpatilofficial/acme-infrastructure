# 14 — Portfolio Build Plan

Goal: build the Acme Sensors reference platform from scratch, in public, at hobby cost, using only
public patterns and code written for this project. Target spend is about $5 a day while running and $0 when torn down.

## Target repo layout (monorepo, three tiers kept as folders)

```
acme-platform/
├── bootstrap/                      # backend.sh + OIDC role (run once per account)
├── modules/                        # local modules, released via git tags (tf-modules/v1.2.0)
│   ├── vpc/  eks/  rds-postgres/  msk-serverless/  observability-hub/  observability-spoke/
│   ├── github-oidc-role/  ecr-central/  app-service/  (irsa + db + secrets for one service)
├── infrastructure/                 # TIER 1
│   ├── shared/{ecr,observability}/
│   └── envs/dev/{platform,apps}/   # layered state, tag discovery
├── platform/                       # TIER 2 (Argo CD app-of-apps)
│   ├── argocd/{base,overlays/dev}/
│   ├── addons/{bases,overlays/dev}/  alb-controller, external-secrets, istio, alloy,
│   │                                           kube-prometheus-stack, strimzi-topic-operator, kyverno
│   └── tenants/{bases,overlays/dev}/
├── deployments/                    # TIER 3
│   └── services/{bases,overlays/dev}/  dashboard-api, telemetry-consumer, photo-worker
├── apps/                           # tiny sample services (Go or Spring Boot) + device simulator
├── observability/                  # Grafonnet dashboards, alerts, SLOs
├── .github/workflows/              # reusable templates + callers, paths-filter
├── docs/                           # ADRs, runbooks, diagrams
└── Makefile                        # make bootstrap | up | rebuild | down
```

## Phases (each phase is demoable on its own)

| Phase | Deliverable | Proves |
|---|---|---|
| 0 | Org with `mgmt`, `shared`, `dev` accounts; SSO; SCP region deny; bootstrap state + OIDC | landing zone, keyless CI |
| 1 | VPC (5 tiers, tagged) + EKS Auto Mode (Graviton) + RDS + layered state + PR plan / main apply | Terraform architecture |
| 2 | Argo CD app-of-apps, ALB controller + TargetGroupBinding, ESO, Istio STRICT mTLS | platform GitOps |
| 3 | Two sample services, multi-arch image pipeline to central ECR (ABAC pull), image-bump PR bot | app delivery |
| 4 | Observability hub in `shared` (Loki + Grafana + AMP), spoke via PrivateLink, dashboards/alerts as code | cross-account observability |
| 5 | Streaming: IoT Core simulator → MSK Serverless/Kafka → consumer → Postgres; Strimzi topics; DLQ | data platform |
| 6 | Security extras: Kyverno policies, Trivy + cosign in CI, GuardDuty | supply chain |
| 7 | DR: `make rebuild` timed end to end, DB PITR runbook, measured RTO in README | operations |
| 8 (opt) | SageMaker Serverless or Bedrock KB module with default-off flag | MLOps |

## Cost guardrails

- EKS control plane about $0.10 an hour: run it for demos and tear it down with `make down`.
- Auto Mode with spot Graviton; no NAT gateway in dev (use VPC endpoints) or a single NAT.
- Aurora Serverless v2 at its minimum ACU, or RDS `t4g.micro`; MSK Serverless only during phase 5.
- AWS Budgets alarm at $20 a month; tag everything `project=acme-platform`.

## What to write in the portfolio README

1. Problem statement (multi-team, multi-env platform), 2. the diagram, 3. the three-tier model,
4. key decisions as ADRs (tag discovery vs. remote_state, rendered manifests, PrivateLink observability,
OIDC + VPN runners, central ECR with ABAC), 5. a demo GIF of `make rebuild`, 6. "what I'd add at larger scale" (more accounts, prod promotion, cross-region DR).

## ADR backlog (write these first, they make the project look senior)

- ADR-001 Three-tier repo split and ownership
- ADR-002 Layered Terraform state + tag-based discovery
- ADR-003 Keyless CI via GitHub OIDC; private API access strategy
- ADR-004 Rendered manifests instead of Helm-in-Argo
- ADR-005 Hub-and-spoke observability over PrivateLink
- ADR-006 Central ECR with ABAC cross-account pulls and upstream mirroring
- ADR-007 EKS Auto Mode vs. managed node groups + cluster-autoscaler
- ADR-008 Secrets ownership: generated vs human-entered secrets in separate path prefixes
