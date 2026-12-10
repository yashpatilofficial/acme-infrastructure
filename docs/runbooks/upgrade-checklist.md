# Upgrade checklist

Every upgrade is a pull request; nothing is upgraded in place.

## Add-on or chart (acme-platform)

- [ ] Read the upstream release notes between the current and target version, especially CRD changes and removed APIs.
- [ ] Bump `charts.env`, run `make render`, review the diff of `rendered.yaml` (CRDs first).
- [ ] `make validate && make test-policies` locally; CI repeats it plus render-drift.
- [ ] Merge, watch `make status`. Roll back with `git revert`. CRDs are not removed on revert, so check that old controllers tolerate the new CRD version.

## Istio

- [ ] Control plane first (`istiod`), data plane follows: restart tenant deployments so sidecars match (`istioctl proxy-status`).
- [ ] Skip at most one minor version per upgrade.
- [ ] Check mTLS share stays at 100% on the golden-signals dashboard.

## Kubernetes (EKS / k3s)

- [ ] `kubectl get --raw /metrics | grep apiserver_requested_deprecated_apis` shows no deprecated API in use.
- [ ] Add-ons support the target version (Argo CD, Istio, Kyverno compatibility matrices).
- [ ] Bump `kubernetes_version` in `envs/<env>/platform`, plan, apply. Auto Mode replaces nodes, and PDBs keep services up.
- [ ] Locally: bump the k3s image in `scripts/cluster-up.sh` and `make rebuild`.

## Go toolchain and libraries (acme-app)

- [ ] Renovate PRs; `go test -race ./...` including the Testcontainers flow test must pass.
