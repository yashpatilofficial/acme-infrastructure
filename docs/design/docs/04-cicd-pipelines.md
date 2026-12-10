# 04 — CI/CD Pipelines (GitHub Actions, keyless)

## Principles

1. **No static cloud keys.** `permissions: id-token: write` + `aws-actions/configure-aws-credentials`;
   one role per repo, trust scoped to `repo:<owner>/<repo>:*` (public GitHub/AWS OIDC guidance).
2. **Reusable workflows** (`workflow_call`) in `.github/workflows/_*.yaml`, referenced by tag.
3. **Path filters** (`dorny/paths-filter`): only changed stacks/overlays get a job.
4. **GitHub Environments** per env for vars, secrets and required reviewers on prod.
5. **Private endpoints stay private**: CI reaches the private EKS API either via a self-hosted runner in the
   VPC (ADR-003, default) or a per-job certificate Client VPN (alternative, documented).

## Workflows

| Workflow | Steps |
|---|---|
| `_terraform-plan` | checkout → OIDC → `init` → `fmt -check` → `validate` → tflint/checkov → `plan` → PR comment |
| `_terraform-apply` | same, `apply` on merge to `main`, prod gated by environment approval |
| `_k8s-validate` | `kustomize build` → kubeconform → `kubectl apply --dry-run=server` |
| `_k8s-bootstrap` | applies only the Argo CD overlay; Argo does the rest |
| `publish-image` | test → build amd64 ‖ arm64 natively → manifest list → Trivy scan → cosign sign → push to central ECR |
| `mirror-images` | JSON list → copy upstream images into `mirror/*` |
| `image-bump` | opens a PR in `deployments/` with the new tag (or Renovate) |
| `dashboards` | Jsonnet compile + diff on PR, apply on merge |

## Flow

```
app PR ─▶ tests, SAST, dependency review
app main ─▶ publish-image ─▶ ECR (tag: <date>-<semver>-<sha8>, multi-arch)
         └▶ image-bump PR ─▶ deployments/ ─▶ validate ─▶ merge ─▶ Argo CD syncs
infra PR ─▶ plan per changed stack ─▶ merge ─▶ apply per changed stack
platform main ─▶ bootstrap Argo overlay (first time) ─▶ Argo syncs add-ons
```

Immutable, commit-traceable tags; rollback is `git revert` in `deployments/`.
