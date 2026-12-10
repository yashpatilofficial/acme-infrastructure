"""Generate architecture.svg, the hand-laid end-to-end diagram.

Run: python3 diagrams/build_architecture_svg.py
Edit coordinates here instead of the SVG itself.
"""
from pathlib import Path
from xml.sax.saxutils import escape

W, H = 1800, 1190
out: list[str] = []

COL = {
    "ci": "#7c3aed",      # CI/CD + GitOps
    "net": "#2563eb",     # user / network traffic
    "data": "#059669",    # data plane
    "tel": "#ea580c",     # telemetry
}


def box(x, y, w, h, lines, fill="#ffffff", stroke="#94a3b8", bold_first=True, size=13, rx=8, dash=None):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="1.4"{d}/>')
    n = len(lines)
    lh = size + 4
    y0 = y + h / 2 - (n - 1) * lh / 2 + size * 0.35
    for i, t in enumerate(lines):
        weight = "600" if (i == 0 and bold_first) else "400"
        fs = size if i == 0 else size - 1.5
        out.append(f'<text x="{x + w / 2}" y="{y0 + i * lh}" font-size="{fs}" font-weight="{weight}" text-anchor="middle">{escape(t)}</text>')


def group(x, y, w, h, title, fill, stroke, size=14):
    out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{fill}" stroke="{stroke}" stroke-width="1.6"/>')
    out.append(f'<text x="{x + 12}" y="{y + 20}" font-size="{size}" font-weight="700" fill="{stroke}">{escape(title)}</text>')


def path(d, kind, dashed=False, width=2.2, label=None, lx=None, ly=None, anchor="middle"):
    c = COL[kind]
    da = ' stroke-dasharray="7 5"' if dashed else ""
    out.append(f'<path d="{d}" fill="none" stroke="{c}" stroke-width="{width}"{da} marker-end="url(#a-{kind})"/>')
    if label:
        out.append(f'<text x="{lx}" y="{ly}" font-size="11.5" font-weight="600" fill="{c}" text-anchor="{anchor}" class="lbl">{escape(label)}</text>')


# ---------- canvas ----------
out.append(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" font-family="Inter, Segoe UI, Helvetica, Arial, sans-serif" fill="#0f172a">')
out.append("<defs>")
for k, c in COL.items():
    out.append(f'<marker id="a-{k}" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{c}"/></marker>')
out.append('<style>.lbl{paint-order:stroke;stroke:#ffffff;stroke-width:4px;stroke-linejoin:round}</style>')
out.append("</defs>")
out.append(f'<rect width="{W}" height="{H}" fill="#ffffff"/>')
out.append('<text x="20" y="34" font-size="22" font-weight="700">Acme Sensors reference platform: end-to-end architecture</text>')
out.append('<text x="20" y="58" font-size="13" fill="#475569">Terraform + three-tier GitOps (Argo CD) on EKS · keyless CI · hub-and-spoke observability · simulated hybrid connectivity. Fictional company; public patterns only.</text>')

# ---------- left column: source & CI ----------
group(20, 80, 320, 640, "Source of truth & CI", "#f5f3ff", "#6d28d9")
repos = [
    ["Terraform module library", "modules/ · semver tags"],
    ["Tier 1 · infrastructure/", "Terraform · layered state"],
    ["Tier 2 · platform/", "Argo CD app-of-apps"],
    ["Tier 3 · deployments/", "Kustomize overlays per env"],
    ["apps/", "API · workers · SPA · simulator"],
    ["observability/", "dashboards & alerts as code"],
    ["Image mirror list", "upstream → private ECR"],
]
for i, r in enumerate(repos):
    box(40, 112 + i * 58, 280, 48, r, fill="#ffffff", stroke="#a78bfa")
box(40, 530, 280, 172, [
    "GitHub Actions",
    "reusable workflow templates (tag-pinned)",
    "paths-filter: one job per changed stack",
    "OIDC → per-repo IAM role (no keys)",
    "in-VPC runner for private API",
    "multi-arch build amd64 ‖ arm64",
    "Trivy · cosign · CodeQL · checkov",
], fill="#ede9fe", stroke="#7c3aed")

# ---------- left column: external actors ----------
group(20, 745, 320, 425, "Users · partners · devices", "#f8fafc", "#334155")
onprem = [
    ["Partner network (sim VPC)", "private API access"],
    ["Legacy Postgres (EC2)", "migration demo source"],
    ["Customers", "→ CloudFront · public ALB"],
    ["Sensor simulator", "MQTT / mTLS, X.509 per device"],
    ["Engineers", "Identity Center + SAML VPN"],
]
for i, r in enumerate(onprem):
    box(40, 778 + i * 77, 280, 54, r, fill="#ffffff", stroke="#94a3b8")

# ---------- AWS org ----------
group(360, 80, 1420, 1090, "AWS Organization · management + shared + workload accounts · primary + DR region", "#fbfdff", "#0f172a", size=15)
group(380, 110, 1380, 82, "Security & governance (applied to every account)", "#fef2f2", "#b91c1c", size=12)
box(400, 136, 420, 46, ["Org CloudTrail · AWS Config", "GuardDuty · Security Hub"], fill="#ffffff", stroke="#fca5a5", size=12)
box(840, 136, 420, 46, ["IAM Identity Center → EKS access entries", "SCP region allow-list · permission sets"], fill="#ffffff", stroke="#fca5a5", size=12)
box(1280, 136, 460, 46, ["Policy as code: Kyverno in-cluster", "checkov / tflint in CI"], fill="#ffffff", stroke="#fca5a5", size=12)

# shared services
group(380, 212, 260, 445, "Shared account", "#ecfeff", "#0e7490", size=13)
box(395, 244, 230, 100, ["Central ECR", "app repos + mirror/* upstream", "ABAC tag-gated cross-acct pull", "cross-region replication (DR)"], fill="#ffffff", stroke="#67e8f9", size=12)
box(395, 356, 230, 62, ["S3 artifacts", "models · job jars · plugins"], fill="#ffffff", stroke="#67e8f9", size=12)
box(395, 430, 230, 52, ["OIDC image-publisher roles", "one per publishing repo"], fill="#ffffff", stroke="#67e8f9", size=12)
box(395, 520, 230, 100, ["Transit Gateway", "connects workload VPCs", "and the partner sim VPC", "(VPN/DX in real life)"], fill="#ffffff", stroke="#67e8f9", size=12)

# workload account
group(660, 212, 780, 945, "Workload account · dev (staging / prod copy this shape)", "#f0fdf4", "#15803d", size=13)
out.append('<text x="680" y="248" font-size="11.5" fill="#475569">Edge: private via TGW (left) · internet-facing (right)</text>')
box(680, 256, 150, 60, ["Internal NLB", "static private IPs"], fill="#ffffff", stroke="#93c5fd", size=12)
box(850, 256, 150, 60, ["Internal ALB", "+ WAFv2 + access logs"], fill="#ffffff", stroke="#93c5fd", size=12)
box(1020, 256, 190, 60, ["CloudFront + WAF", "S3 SPAs (OAC)"], fill="#ffffff", stroke="#93c5fd", size=12)
box(1230, 256, 190, 60, ["Public ALB + WAF", "managed rule groups"], fill="#ffffff", stroke="#93c5fd", size=12)

group(680, 340, 740, 380, "EKS Auto Mode · Istio mTLS", "#ffffff", "#166534", size=12.5)
box(700, 376, 170, 64, ["Argo CD", "app-of-apps", "prune + selfHeal"], fill="#f5f3ff", stroke="#a78bfa", size=12)
box(700, 456, 170, 156, ["Cluster services", "AWS LB controller", "External Secrets", "Istio + Kiali", "Strimzi topic operator", "Kyverno", "kube-prometheus-stack"], fill="#f8fafc", stroke="#94a3b8", size=12)
box(700, 628, 170, 76, ["Auto Mode NodePools", "general (mixed arch)", "private-ingress (tainted)"], fill="#f8fafc", stroke="#94a3b8", size=12)
box(900, 376, 200, 64, ["Istio ingress gateways", "public · private", "TargetGroupBinding"], fill="#f8fafc", stroke="#94a3b8", size=12)
box(900, 470, 200, 112, ["dashboard-api · workers", "Deployment · HPA · PDB", "pod identity SA", "ExternalSecret ← Secrets Mgr", "VirtualService · ServiceMonitor"], fill="#ffffff", stroke="#16a34a", size=12)
box(1130, 470, 140, 62, ["Grafana Alloy", "DaemonSet · pod role"], fill="#fff7ed", stroke="#fdba74", size=12)
box(1290, 376, 116, 160, ["Interface", "VPC endpoints", "loki-svc", "aps (AMP)", "monitoring · iam", "sts · ecr · logs"], fill="#fff7ed", stroke="#fdba74", size=12)

out.append('<text x="680" y="748" font-size="11.5" fill="#475569">Data, streaming &amp; ML</text>')
data = [
    [(680, 758), ["MSK Serverless", "IAM auth"]],
    [(870, 758), ["Stream job (Flink)", "event-time windows + DLQ"]],
    [(1060, 758), ["MSK Connect", "S3 sink → data lake"]],
    [(1250, 758), ["AWS IoT Core", "MQTT mTLS → rule → Kafka"]],
    [(680, 838), ["Aurora Serverless v2", "one DB per service"]],
    [(870, 838), ["AWS DMS", "full load + CDC (demo)"]],
    [(1060, 838), ["Secrets Manager", "→ External Secrets → pods"]],
    [(1250, 838), ["SageMaker Serverless", "optional ML phase"]],
    [(680, 918), ["S3", "uploads · data lake · logs"]],
    [(870, 918), ["Athena", "queries the S3 data lake"]],
    [(1060, 918), ["CloudWatch alarms", "RDS · DMS · ALB · WAF → SNS"]],
    [(1250, 918), ["GuardDuty EKS", "runtime monitoring"]],
]
for (x, y), lines in data:
    box(x, y, 170, 62, lines, fill="#ffffff", stroke="#6ee7b7", size=12)
out.append('<text x="680" y="1010" font-size="11.5" fill="#475569">All resources come from versioned shared modules; state split per stack; stacks discover each other by tags.</text>')

# observability account
group(1460, 212, 300, 500, "Observability account (hub)", "#fff7ed", "#c2410c", size=13)
box(1480, 248, 260, 56, ["NLB + VPC endpoint service", "allow-listed worker accounts"], fill="#ffffff", stroke="#fdba74", size=12)
box(1480, 324, 260, 56, ["Loki", "pod role · S3 backend"], fill="#ffffff", stroke="#fdba74", size=12)
box(1480, 400, 260, 50, ["S3 log store", "versioned · lifecycle expiry"], fill="#ffffff", stroke="#fdba74", size=12)
box(1480, 470, 260, 56, ["Amazon Managed Prometheus", "cross-account write / read roles"], fill="#ffffff", stroke="#fdba74", size=12)
box(1480, 546, 260, 76, ["Grafana (operator)", "queries Loki + AMP", "dashboards / alerts as code", "SLO burn-rate alerts"], fill="#ffffff", stroke="#fdba74", size=12)
box(1480, 638, 260, 54, ["Runs on small EKS / ECS", "same Tier 1 / Tier 2 pattern"], fill="#ffffff", stroke="#fdba74", size=12)

# legend
group(1460, 732, 300, 220, "Legend", "#ffffff", "#334155", size=13)
leg = [("ci", False, "CI/CD: plan/apply, kubectl, grr apply"),
       ("ci", True, "GitOps: Argo CD pulls Git"),
       ("net", False, "User / network traffic"),
       ("net", True, "Engineer access (Client VPN)"),
       ("data", False, "Data flow"),
       ("tel", False, "Telemetry (PrivateLink / SigV4)")]
for i, (k, dsh, t) in enumerate(leg):
    yy = 772 + i * 28
    da = ' stroke-dasharray="7 5"' if dsh else ""
    out.append(f'<path d="M1478,{yy} H1540" stroke="{COL[k]}" stroke-width="2.4"{da} marker-end="url(#a-{k})"/>')
    out.append(f'<text x="1552" y="{yy + 4}" font-size="12">{escape(t)}</text>')
box(1460, 966, 300, 190, [
    "Delivery order (bring-up & DR)",
    "1 VPC → EKS → managed add-ons",
    "2 LB controller · Istio · PrivateLink · TGW",
    "3 Argo CD → External Secrets",
    "4 tenants (ns, SA, RBAC)",
    "5 workloads from deployments repo",
    "Rollback = git revert; Argo re-syncs",
], fill="#f8fafc", stroke="#94a3b8", size=12)

# ---------- arrows: CI ----------
path("M320,612 H346 V200 H1610", "ci", width=2.6, label="terraform plan / apply · dashboards apply (OIDC)", lx=760, ly=204)
for x in (510, 1050, 1610):
    path(f"M{x},200 V212", "ci", width=2.6)
path("M320,650 H362 V300 H395", "ci", label="push images", lx=322, ly=642, anchor="start")
path("M320,690 H676 V408 H700", "ci", label="kubectl apply argocd overlay", lx=500, ly=684)
# GitOps pulls
path("M700,394 H666 V728 H352 V321 H320", "ci", dashed=True, label="Argo CD pulls tier 2 + 3", lx=500, ly=722)
path("M352,321 V265 H320", "ci", dashed=True)
path("M785,440 V456", "ci", dashed=True)
path("M870,424 H886 V520 H900", "ci", dashed=True)

# ---------- arrows: network ----------
path("M320,805 H370 V560 H395", "net", label="private traffic", lx=322, ly=822, anchor="start")
path("M625,570 H650 V286 H680", "net", label="via TGW", lx=632, ly=242)
path("M830,286 H850", "net")
path("M960,316 V376", "net")
path("M1300,316 V358 H1070 V376", "net")
path("M1000,440 V470", "net")
path("M320,1086 H645 V694 H680", "net", dashed=True, label="SAML Client VPN", lx=500, ly=1080)
# partner, legacy DB, devices
path("M320,882 H378 V610 H395", "data", label="DB", lx=330, ly=876, anchor="start")
path("M510,620 V1062 H1050 V884 H1040", "data", label="legacy DB → DMS CDC", lx=780, ly=1056)
path("M320,1036 H355 V1124 H1430 V790 H1420", "data", label="MQTT / mTLS", lx=900, ly=1118)

# ---------- arrows: data ----------
path("M930,582 V736 H765 V758", "data")
path("M910,582 V724 H858 V856 H850", "data")
path("M1080,582 V736 H1240 V870 H1250", "data", label="inference", lx=1160, ly=730)
path("M850,790 H870", "data")
path("M870,884 H850", "data")

# ---------- arrows: telemetry ----------
path("M1100,500 H1130", "tel")
path("M1270,500 H1290", "tel")
path("M1406,410 H1450 V276 H1480", "tel", label="PrivateLink logs", lx=1410, ly=268, anchor="start")
path("M1406,498 H1480", "tel", label="SigV4 remote_write", lx=1443, ly=490)
path("M1610,304 V324", "tel")
path("M1610,380 V400", "tel")
path("M1600,546 V526", "tel")

out.append("</svg>")
Path(__file__).with_name("architecture.svg").write_text("\n".join(out))
print("wrote architecture.svg")
