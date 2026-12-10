# 05 — Kubernetes Platform & Three-Tier GitOps

## 5.1 Three tiers

| Tier | Folder | Tooling | Applies |
|---|---|---|---|
| 1 Infrastructure | `infrastructure/` | Terraform | VPC, EKS, data services, IAM, VPN, secrets |
| 2 Platform | `platform/` | Kustomize + Argo CD (app-of-apps) | Argo CD, controllers, mesh, observability agents, namespaces, service accounts |
| 3 Deployments | `deployments/` | Kustomize + Argo CD | Deployments, Services, HPA, PDB, ExternalSecret, VirtualService, ServiceMonitor |

Hand-offs: Tier 1 → 2 is the cluster plus pod IAM roles. Tier 2 → 3 is namespaces, ServiceAccounts, a
`ClusterSecretStore`, an `AppProject` and a parent `Application` pointing at `deployments/services/overlays/<env>`.

Bring-up order (also the DR order): **VPC → EKS → add-ons → load-balancer controller / mesh → Argo CD →
External Secrets → team namespaces → workloads**.

## 5.2 Repo layout (Tier 2)

```
platform/
├── argocd/{base,overlays/<env>}/       # the only thing CI applies with kubectl
│   └── base/<chart-version>/           # `helm template` output committed (rendered manifests)
├── addons/{bases,overlays/<env>}/<component>/   # each with its child Application
└── tenants/{bases,overlays/<env>}/<team>/
```
- **Rendered manifests**: chart output is committed, so an upgrade is a reviewable diff (ADR-004).
- Applications use `automated: {prune: true, selfHeal: true}`; `ignoreDifferences` on `/spec/replicas` where an HPA owns replicas.

## 5.3 Cluster services

| Component | Role |
|---|---|
| AWS Load Balancer Controller | `TargetGroupBinding` attaches gateway pods to Terraform-owned target groups (TF owns LBs, k8s owns targets) |
| External Secrets Operator | `ClusterSecretStore` → Secrets Manager |
| Istio (+ Kiali) | STRICT mTLS, ingress gateway, AuthorizationPolicies |
| Grafana Alloy | logs → central Loki, metrics → AMP |
| kube-prometheus-stack | in-cluster scrape, ServiceMonitors, Alertmanager |
| Strimzi Topic Operator | `KafkaTopic` CRs in Git |
| Kyverno | policies: no `:latest`, registry allow-list, required labels and resources |
| metrics-server | HPA |

## 5.4 EKS Auto Mode node pools

```yaml
apiVersion: karpenter.sh/v1
kind: NodePool
metadata: { name: general }
spec:
  template:
    spec:
      requirements:
        - { key: kubernetes.io/arch,           operator: In, values: [arm64, amd64] }
        - { key: karpenter.sh/capacity-type,   operator: In, values: [spot, on-demand] }
      nodeClassRef: { group: eks.amazonaws.com, kind: NodeClass, name: default }
  limits: { cpu: "32" }
```
Multi-arch images let the scheduler prefer cheaper Graviton/spot. A second tainted pool can pin
stateful or ingress pods to specific subnets via NodeClass `subnetSelectorTerms` using the same `net-tier` tags.

## 5.5 Workload conventions (Tier 3)

Per service base: Deployment (probes, requests/limits), Service, PDB, HPA, ServiceMonitor,
VirtualService, one ExternalSecret per secret. Overlays patch image tag, secret keys, HPA bounds and
config. Placeholder values like `<PATCH-ME>` make a missing patch fail validation loudly.

## 5.6 Upgrade practice (documented as a runbook)

Check the support matrix for each add-on → upgrade the mesh and controllers first → upgrade the cluster
one minor version in dev → smoke tests + post-upgrade mesh tests → promote. Keep an
upgrade-readiness checklist (APIs removed, PDBs allowing disruption, subnet IP headroom, RBAC changes).
