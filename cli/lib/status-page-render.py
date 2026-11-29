"""status-page renderer (RM-199) — markdown state → one self-contained HTML page.

Stdlib only; run with `python3 -I`. Every piece of source text is passed
through html.escape: the page is meant to be shared, and the sources it
renders were written by people and models (XSS rule, rules/common/security.md).

Modes:
  state    — a consigliere `state.md` (six fixed `## ` sections of `- ` bullets)
  roadmap  — `docs/roadmap.md` (`### RM-NNN — title` blocks under clusters)

The rendered item set is embedded (base64 JSON) so the next render can report
what changed: stdout lines `added|<section>|<text>` / `removed|<section>|<text>`.
"""

import argparse
import base64
import datetime
import html
import json
import os
import re
import sys
import tempfile

STATE_SECTIONS = [
    "Status by workstream",
    "Blockers",
    "Decisions",
    "System & area map",
    "Actions",
    "Political risk",
]
ATTENTION = ("Blockers", "Actions")
PRIVATE = "Political risk"
SRC_RE = re.compile(r"\s*\((src:[^)]*)\)\s*$")
UPDATED_RE = re.compile(r"<!--\s*updated:\s*([^·>]*)")
EMBED_RE = re.compile(r"<!-- octopus-status-items:([A-Za-z0-9+/=]*) -->")


def parse_state(text):
    title, updated, sections, current = "", "", {s: [] for s in STATE_SECTIONS}, None
    for line in text.splitlines():
        m = UPDATED_RE.search(line)
        if m and not updated:
            updated = m.group(1).strip()
            continue
        if line.startswith("# ") and not title:
            title = line[2:].strip()
        elif line.startswith("## "):
            name = line[3:].strip()
            current = name if name in sections else None
        elif current and line.startswith("- "):
            sections[current].append(line[2:].strip())
    return title, updated, sections


def parse_roadmap(text):
    """Group RM blocks by their cluster; each item carries its key fields."""
    items, cluster, item = [], "Unclustered", None
    for line in text.splitlines():
        if line.startswith("### Cluster "):
            cluster = line[4:].strip()
            item = None
        elif re.match(r"^### RM-\d+ — ", line):
            rm, title = line[4:].split(" — ", 1)
            item = {"cluster": cluster, "id": rm, "title": title.strip(), "priority": "", "status": "", "effort": ""}
            items.append(item)
        elif item and line.startswith("- **"):
            m = re.match(r"^- \*\*(Priority|Status|Effort):\*\*\s*(.+)$", line)
            if m:
                item[m.group(1).lower()] = m.group(2).strip()
        elif line.startswith("## ") or line.startswith("### "):
            item = None
    return items


def split_src(text):
    m = SRC_RE.search(text)
    return (text[: m.start()], m.group(1)) if m else (text, "")


def render_bullet(text):
    body, src = split_src(text)
    src_html = f' <code class="src">{html.escape(src)}</code>' if src else ""
    return f"<li>{html.escape(body)}{src_html}</li>"


CSS = """
:root{--bg:#f7f7f5;--fg:#1d1d1b;--muted:#6b6b66;--card:#fff;--line:#e4e4df;--warn:#b45309;--warn-bg:#fff7ed}
@media (prefers-color-scheme: dark){:root{--bg:#141413;--fg:#ececea;--muted:#9c9c96;--card:#1d1d1b;--line:#2e2e2b;--warn:#f59e0b;--warn-bg:#2a1f0e}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.55 system-ui,-apple-system,Segoe UI,sans-serif}
main{max-width:960px;margin:0 auto;padding:32px 16px 64px}
header h1{font-size:26px;margin:0 0 4px}header p{margin:0;color:var(--muted);font-size:13px}
section{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px 20px;margin-top:16px}
section h2{font-size:15px;margin:0 0 8px;text-transform:uppercase;letter-spacing:.04em;color:var(--muted)}
section.attention{border-color:var(--warn);background:var(--warn-bg)}section.attention h2{color:var(--warn)}
ul{margin:0;padding-left:20px}li{margin:4px 0}
code.src{font-size:11px;color:var(--muted);background:transparent;white-space:nowrap}
.empty{color:var(--muted);font-style:italic}
table{width:100%;border-collapse:collapse;font-size:14px}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--line);vertical-align:top}
th{color:var(--muted);font-weight:600;font-size:12px;text-transform:uppercase}
.kpis{display:flex;gap:12px;flex-wrap:wrap;margin-top:16px}.kpi{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:10px 14px;min-width:110px}
.kpi b{display:block;font-size:22px}.kpi span{color:var(--muted);font-size:12px}
footer{margin-top:24px;color:var(--muted);font-size:12px}
"""


def page(title, subtitle, body, items):
    """Return (html, items); the item set is embedded so the next render can diff."""
    embed = base64.b64encode(json.dumps(items, ensure_ascii=False).encode()).decode()
    html_out = (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        f"<title>{html.escape(title)}</title><style>{CSS}</style></head><body><main>"
        f"<header><h1>{html.escape(title)}</h1><p>{html.escape(subtitle)}</p></header>"
        f"{body}<footer>Generated by octopus status-page. Every item cites its source; "
        "nothing here is asserted beyond what the source records.</footer>"
        f"</main></body></html>\n<!-- octopus-status-items:{embed} -->\n"
    )
    return html_out, {tuple(i) for i in items}


def render_state(text, include_private):
    title, updated, sections = parse_state(text)
    order = list(ATTENTION) + [s for s in STATE_SECTIONS if s not in ATTENTION]
    items, body = [], []
    for name in order:
        if name == PRIVATE and not include_private:
            continue
        bullets = sections[name]
        items += [[name, b] for b in bullets]
        cls = ' class="attention"' if name in ATTENTION and bullets else ""
        inner = "<ul>" + "".join(render_bullet(b) for b in bullets) + "</ul>" if bullets else '<p class="empty">Nothing recorded.</p>'
        body.append(f"<section{cls}><h2>{html.escape(name)}</h2>{inner}</section>")
    sub = f"State updated {updated or 'unknown'} · rendered {now()}"
    return page(title.replace("Current state — ", "") or "Status", sub, "".join(body), items)


def render_roadmap(text):
    rms = parse_roadmap(text)
    counts = {}
    for r in rms:
        key = r["status"].split()[0].lower() if r["status"] else "unknown"
        counts[key] = counts.get(key, 0) + 1
    kpis = "".join(f'<div class="kpi"><b>{n}</b><span>{html.escape(k)}</span></div>' for k, n in sorted(counts.items()))
    blocked = [r for r in rms if r["status"].lower().startswith("blocked")]
    body = [f'<div class="kpis">{kpis}</div>']
    if blocked:
        body.append('<section class="attention"><h2>Blocked</h2><ul>' + "".join(
            f"<li>{html.escape(r['id'])} — {html.escape(r['title'])}</li>" for r in blocked) + "</ul></section>")
    clusters = {}
    for r in rms:
        clusters.setdefault(r["cluster"], []).append(r)
    for name, group in clusters.items():
        rows = "".join(
            f"<tr><td>{html.escape(r['id'])}</td><td>{html.escape(r['title'])}</td>"
            f"<td>{html.escape(r['priority'])}</td><td>{html.escape(r['effort'])}</td><td>{html.escape(r['status'])}</td></tr>"
            for r in group)
        body.append(f"<section><h2>{html.escape(name)}</h2><table><tr><th>ID</th><th>Item</th>"
                    f"<th>Priority</th><th>Effort</th><th>Status</th></tr>{rows}</table></section>")
    items = [[r["cluster"], f"{r['id']} {r['title']} [{r['status']}]"] for r in rms]
    return page("Roadmap", f"{len(rms)} items · rendered {now()}", "".join(body), items)


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")


def previous_items(path):
    if os.path.islink(path):
        return None
    try:
        with open(path, encoding="utf-8") as fh:
            m = EMBED_RE.search(fh.read())
        return {tuple(i) for i in json.loads(base64.b64decode(m.group(1)))} if m else None
    except (OSError, ValueError):
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["state", "roadmap"], required=True)
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--include-political-risk", action="store_true")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as fh:
        text = fh.read()
    out, after = render_state(text, args.include_political_risk) if args.mode == "state" else render_roadmap(text)

    before = previous_items(args.out)
    # Write beside the target and swap it in: a link at the output path is
    # replaced, never followed.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(args.out)), prefix=".status-page-")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(out)
    os.chmod(tmp, 0o644)
    os.replace(tmp, args.out)

    if before is None:
        print(f"created|-|{len(after)} items")
        return
    added, removed = sorted(after - before), sorted(before - after)
    for sec, txt in added:
        print(f"added|{sec}|{txt}")
    for sec, txt in removed:
        print(f"removed|{sec}|{txt}")
    if not added and not removed:
        print("unchanged|-|-")


if __name__ == "__main__":
    sys.exit(main())
