# 01 — System Overview: Acme Sensors (fictional)

## Scenario

**Acme Sensors** is a fictional company selling connected environmental sensors plus a web dashboard.
It needs a cloud platform that several product teams can share safely.

| Domain | What it does | Workload shape |
|---|---|---|
| **dashboard** | Customer web app: sites, sensors, readings, alerts | REST API + worker on EKS, React SPA on CloudFront, PostgreSQL, Kafka |
| **telemetry** | Ingests sensor readings | Device simulator → AWS IoT Core (MQTT/mTLS) → Kafka → consumers → PostgreSQL |
| **ml** (optional) | Classifies uploaded site photos | Model endpoint (SageMaker Serverless) called by an EKS worker |
| **observability** | Central logs, metrics and dashboards for all accounts | Loki + Amazon Managed Prometheus + Grafana |
| **legacy-migration demo** | Shows a database migration | Self-managed Postgres on EC2 → RDS via AWS DMS (CDC) |

## Platform pillars

1. **Multi-account landing zone**: workload isolation, a shared-services account and security guardrails. → [02](02-aws-landing-zone.md)
2. **Versioned Terraform modules + layered state**: small blast radius, independent stacks. → [03](03-terraform-architecture.md)
3. **Keyless CI/CD**: GitHub Actions → AWS via OIDC with reusable workflows. → [04](04-cicd-pipelines.md)
4. **Three-tier GitOps**: infrastructure → platform add-ons → application deployments. → [05](05-kubernetes-platform-gitops.md)
5. **Hub-and-spoke observability over PrivateLink**. → [08](08-observability.md)

Supporting docs: networking [06](06-networking.md), data/streaming [07](07-data-and-streaming.md),
security [09](09-security.md), DR & ops [10](10-dr-and-operations.md), ML [11](11-ml-ai-workloads.md),
IoT [12](12-iot-pipeline.md), build plan [14](14-portfolio-build-plan.md).

## Request path, end to end

```
Browser ─▶ CloudFront (SPA) ─▶ API: ALB + WAF ─▶ Istio ingress gateway ─▶ dashboard-api pod (mTLS)
                                                      ├─ PostgreSQL (creds: External Secrets ← Secrets Manager)
                                                      ├─ Kafka (IAM auth via pod identity)
                                                      └─ S3 (pod identity)
Sensor simulator ─MQTT/mTLS─▶ IoT Core ─rule─▶ Kafka "readings" ─▶ telemetry-consumer ─▶ PostgreSQL
Every pod ─▶ Grafana Alloy ─PrivateLink─▶ central Loki / AMP ─▶ Grafana (dashboards & alerts as code)
```
