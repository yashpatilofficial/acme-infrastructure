# 12 — IoT Pipeline (simulated devices)

```
sensor-sim (Python, N virtual devices, X.509 certs)
   ▼ MQTT over mTLS   topic: acme/sensors/{site}/{device}/readings   payload: JSON or Protobuf
AWS IoT Core (Terraform: thing group, policy scoped to the client's own topic, certs from a dev CA)
   ▼ IoT rule (SQL filter)
Kafka topic readings.raw  ─▶ stream job ─▶ telemetry-consumer (EKS) ─▶ Postgres ─▶ Grafana panel
   ▲
commands: dashboard-api ─▶ IoT Core publish to acme/sensors/{site}/{device}/cmd (QoS 1, retry)
```

- Per-device policy uses `${iot:Connection.Thing.ThingName}` so a device can only use its own topics.
- Schema in a small Protobuf/JSON-schema package shared by the simulator and consumer.
- Load test: ramp to 1k simulated devices and record consumer lag and DB write latency in Grafana.
