# 07 — Data & Streaming

| Component | Acme design |
|---|---|
| PostgreSQL | Aurora Serverless v2 (or RDS `t4g`), one database per service; Terraform's `postgresql` provider creates DBs, roles (app / read-only / migrations) and extensions |
| Kafka | MSK Serverless with IAM auth; bootstrap brokers in Secrets Manager → ExternalSecret |
| Topics | Strimzi `KafkaTopic` CRs in Git (partitions, retention) |
| Stream processing | one Flink (Managed Service for Apache Flink) or Kafka Streams job: event-time windows, watermarks, late-event DLQ |
| IoT ingest | IoT Core rule → Kafka (or Kinesis) |
| Archive | Kafka → S3 sink (MSK Connect) → Athena |
| Migration demo | DMS full load + CDC: self-managed Postgres on EC2 ("legacy") → RDS; table mappings as JSON in Git |

## Flow

```
IoT Core ─▶ topic readings.raw ─▶ stream job (validate, window, enrich) ─▶ readings.clean ─▶ telemetry-consumer ─▶ Postgres
                                                     └▶ readings.dlq
dashboard-api ─▶ topic alerts ─▶ notifier worker
any topic ─▶ S3 sink ─▶ Athena
legacy Postgres ─DMS CDC─▶ RDS ─▶ cut-over by changing one secret value + rollout restart
```

## Conventions

- Flyway migrations per service, versioned in the app repo.
- Explicit operator UIDs in stream jobs so savepoints survive code changes.
- CloudWatch alarms on DB CPU, connections and replica lag, DMS task state and latency, and consumer lag.
