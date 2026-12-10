"""Build index.html: the hand-laid SVG plus the Mermaid diagrams (rendered in-browser from a CDN)."""
import html
from pathlib import Path

d = Path(__file__).parent
mermaid = [
    ("three-tier-gitops", "Three-tier GitOps: hand-offs between tiers"),
    ("gitops-delivery-flow", "Delivery flow: commit to running pod"),
    ("observability-hub-spoke", "Observability: hub and spoke over PrivateLink"),
    ("architecture", "End-to-end (Mermaid auto-layout, editable source)"),
]
parts = ['<section><h2>End-to-end architecture</h2><img src="architecture.svg" alt="End-to-end architecture"></section>']
for name, title in mermaid:
    src = (d / f"{name}.mmd").read_text()
    parts.append(f'<section><h2>{title}</h2><pre class="mermaid" id="{name}">{html.escape(src)}</pre></section>')
page = f"""<!DOCTYPE html><html><head><meta charset="utf-8"><title>Platform architecture diagrams</title>
<style>body{{font-family:system-ui,sans-serif;margin:24px;color:#0f172a}}section{{margin-bottom:56px}}img{{max-width:100%;border:1px solid #e2e8f0}}pre.mermaid{{background:#fff}}</style></head>
<body><h1>Acme Sensors reference platform: diagrams</h1>
<p>The first diagram is a static SVG. The rest are Mermaid, rendered in the browser (needs internet to load Mermaid).</p>
{''.join(parts)}
<script type="module">import mermaid from "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs";
mermaid.initialize({{startOnLoad:false,flowchart:{{htmlLabels:true}}}});
window.renderErrors=[];
for (const el of document.querySelectorAll("pre.mermaid")) {{
  try {{ const {{svg}} = await mermaid.render("svg-"+el.id, el.textContent); el.innerHTML = svg; }}
  catch(e) {{ window.renderErrors.push(el.id+": "+e.message); }}
}}
window.renderDone=true;</script></body></html>"""
(d / "index.html").write_text(page)
print("wrote index.html")
