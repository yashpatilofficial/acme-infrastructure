# 11 — ML / AI Workloads (optional phase)

## Model serving

- Public pretrained image classifier packaged for **SageMaker Serverless Inference** (cheap when idle).
- Terraform module owns the model, endpoint config and endpoint (`create_before_destroy` on model/config,
  `prevent_destroy` on endpoint). Off by default (`enable_ml = false`).
- The app pipeline publishes the image (digest) and model archive (versioned S3 key); a reviewed PR updates
  the Terraform inputs → new endpoint config → blue/green update with CloudWatch rollback alarms.
- **Single-writer rule:** only Terraform mutates the endpoint. Document this in an ADR to avoid two
  tools fighting over the same resource.
- Caller: `photo-worker` on EKS consumes `photos.uploaded`, invokes the endpoint with a pod role scoped to that endpoint ARN.

## RAG assistant (alternative)

Bedrock Knowledge Base over an S3 docs bucket, provisioned by Terraform; invocation logs → Firehose → S3;
CloudWatch dashboard + alarms (errors, latency, throttles).
