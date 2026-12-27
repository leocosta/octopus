"""status-page renderer (RM-199) — markdown state → one self-contained HTML page.

Stdlib only; run with `python3 -I`. Every piece of source text is passed
through html.escape: the page is meant to be shared, and the sources it
renders were written by people and models (XSS rule, rules/common/security.md).

Modes:
  state    — a consigliere `state.md` (six fixed `## ` sections of `- ` bullets)
  roadmap  — `docs/roadmap.md` (`### RM-NNN — title` blocks under clusters)
  investigation — `findings.json` (+ `hypotheses.json`) from `octopus investigate`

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
.verdict{font-size:20px;font-weight:600}.muted{color:var(--muted);font-size:13px}.scroll{overflow-x:auto}
details{margin:4px 0}summary{cursor:pointer;color:var(--muted);font-size:13px}h3{font-size:15px;margin:14px 0 4px}
svg.timeline{width:100%;height:auto;display:block}svg.timeline .all{fill:var(--line)}svg.timeline .flag{fill:var(--warn)}
svg.timeline text{fill:var(--muted);font-size:11px}td{overflow-wrap:anywhere}
table.origins td{overflow-wrap:normal}table.origins td:first-child{white-space:nowrap;font-family:ui-monospace,monospace}
"""


FOOTER = ("Generated by octopus status-page. Every item cites its source; "
          "nothing here is asserted beyond what the source records.")


def page(title, subtitle, body, items, footer=FOOTER):
    """Return (html, items); the item set is embedded so the next render can diff."""
    embed = base64.b64encode(json.dumps(items, ensure_ascii=False).encode()).decode()
    html_out = (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        f"<title>{html.escape(title)}</title><style>{CSS}</style></head><body><main>"
        f"<header><h1>{html.escape(title)}</h1><p>{html.escape(subtitle)}</p></header>"
        f"{body}<footer>{html.escape(footer)}</footer>"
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


def section(title, inner, attention=False):
    cls = ' class="attention"' if attention else ""
    return f"<section{cls}><h2>{html.escape(title)}</h2>{inner}</section>"


def table(headers, rows):
    """Rows of plain values; every cell is escaped."""
    head = "".join(f"<th>{html.escape(h)}</th>" for h in headers)
    body = "".join("<tr>" + "".join(f"<td>{html.escape('' if c is None else str(c))}</td>" for c in r) + "</tr>" for r in rows)
    return f'<div class="scroll"><table><tr>{head}</tr>{body}</table></div>'


def bullets(texts):
    return "<ul>" + "".join(f"<li>{html.escape(t)}</li>" for t in texts) + "</ul>"


def timeline_svg(line):
    """Events over time as inline bars; the flagged share is drawn on top."""
    buckets = line["buckets"]
    count = max(b[0] for b in buckets) + 1
    peak = max(b[1] for b in buckets) or 1
    width, height = 900, 120
    step = width / count
    bars = "".join(
        f'<rect class="{cls}" x="{b * step:.1f}" y="{height - n / peak * height:.1f}" '
        f'width="{max(step - 1, 0.8):.1f}" height="{n / peak * height:.1f}"/>'
        for b, total, flagged in buckets for cls, n in (("all", total), ("flag", flagged)) if n)
    start = datetime.datetime.strptime(line["start"], "%Y-%m-%dT%H:%M:%SZ")
    end = start + datetime.timedelta(seconds=line["step"] * count)
    label = f"Events over time, {peak} at the busiest point"
    return (f'<svg class="timeline" viewBox="0 0 {width} {height + 18}" role="img" aria-label="{html.escape(label)}">{bars}'
            f'<text x="0" y="{height + 14}">{start:%Y-%m-%d %H:%M}</text>'
            f'<text x="{width}" y="{height + 14}" text-anchor="end">{end:%Y-%m-%d %H:%M} UTC</text></svg>'
            f'<p class="muted">{html.escape(label)}. Highlighted: the calls behind the evidence.</p>')


def evidence_block(e):
    facts = [f"{e['measured']} (limit {e['limit']}), {e['total']} in total, {e['from']} to {e['to']}"]
    if e["route"]:
        facts.append(f"{e['method'] or ''} {e['route']}".strip())
    if e["also"]:
        facts.append("Same calls also seen as " + ", ".join(e["also"]))
    if e["answers"]:
        facts.append("Answers: " + ", ".join(f"{n} {k}" for k, n in e["answers"].items()))
    facts += [f"Points to an attack: {t}" for t in e["observations"]]
    facts += [f"Fits an attack, but proves nothing: {t}" for t in e.get("hints", [])]
    facts += [f"Points away: {p['title']}. {p['detail']}" for p in e["patterns"]]
    rows = [(v["ref"], v["time"], ", ".join(v["clients"]), f"{v['method']} {v['route'] or ''}".strip(),
             v["status"] or v["outcome"], v["agent"]) for v in e["events"]]
    events = table(["Line", "Time (UTC)", "Client", "Call", "Answer", "User agent"], rows)
    return (f'<h3 id="{html.escape(e["id"])}">{html.escape(e["id"])} · {html.escape(e["client"])} · {html.escape(e["label"])}</h3>'
            f"{bullets(facts)}<details><summary>Example events</summary>{events}</details>")


def story_block(s):
    facts = [f"{t['client']}: {t['how']}" for t in s["ties"][:20]]
    if s["entered"]:
        facts.insert(0, f"First login accepted after failures: {s['entered']}")
    if not any(k in s["totals"] for k in ("changed", "signed in", "signed up", "read")):
        facts.insert(0, "No call is known to have worked.")
    rows = [(e["from"], e["to"], e["result"], f"{e['method'] or ''} {e['route'] or ''}".strip()
             or f"{e['resources']} different routes", e["count"], e["resources"] or "") for e in s["steps"]]
    more = f'<p class="muted">{s["omitted"]} other kinds of call are not listed.</p>' if s["omitted"] else ""
    totals = ", ".join(f"{n} {k}" for k, n in s["totals"].items())
    return (f"<h3>{html.escape(s['client'])}</h3><p>{html.escape(totals)}</p>{bullets(facts) if facts else ''}"
            + table(["First (UTC)", "Last (UTC)", "Result", "Call", "Times", "Different ids"], rows) + more)


def origins_section(origins):
    rows = [(o["address"], o["client"], o["country"], o["network"], o["calls"], o["worked"], o["from"].replace("T", " ")[:19], o["to"].replace("T", " ")[:19],
             ", ".join(o["part_of"]), o["reading"]) for o in origins["addresses"]]
    more = f'<p class="muted">{origins["omitted"]} more addresses are not listed.</p>' if origins["omitted"] else ""
    return section("Confidential: real addresses", "<p>Personal data. Share it only with those who handle the incident.</p>" + (
        table(["Address", "Client", "Country", "Network", "Calls", "Worked", "First (UTC)", "Last (UTC)", "Part of", "Read as"], rows).replace('<table>', '<table class="origins">')
        if rows else '<p class="empty">No address to show.</p>') + more
        + '<p class="muted">An address is not a person, and a victim or a shared address can be here: check before you block. "One of many" is an address seen only in '
          "an attack spread over many; the ones where a call worked may be ordinary visitors. "
          "A VPN, a proxy or a cloud server hides the real place.</p>", True)


def render_investigation(findings, hypotheses, origins=None):
    f = findings
    body = [origins_section(origins)] if origins else []
    body += [section("Verdict", f'<p class="verdict">{html.escape(f["verdict"].capitalize())} '
                    f'<span class="muted">confidence: {html.escape(f["confidence"])}</span></p>'
                    f"<p>{html.escape(f['reason'])}</p>", f["verdict"] == "likely attack")]
    if f["check_first"]:
        body.append(section("Check first", bullets(
            [f"{', '.join(c['accounts'][:20])}: login accepted after a run of failures ({c['evidence']})"
             + (f", and {len(c['accounts']) - 20} more" if len(c["accounts"]) > 20 else "") for c in f["check_first"]]), True))
    if f.get("registrations"):
        body.append(section("Accounts that may be the attacker's", bullets(
            [f"{r['time']}: sign-up accepted from {r['client']} ({r['route']})" for r in f["registrations"]]), True))
    if f["clients"]:
        def rows(background):
            return table(["Client", "Country", "Verdict", "Confidence", "Why", "Evidence"], [
                (c["client"], c.get("country"), c["verdict"], c["confidence"], " ".join(filter(None, [c["reason"], c["capped"]])),
                 ", ".join(c["evidence"])) for c in f["clients"] if c.get("background", False) == background])
        scans = f.get("scans", 0)
        body.append(section("Clients", (rows(False) if len(f["clients"]) > scans else "") + (
            f"<details><summary>{scans} scans that found nothing</summary>{rows(True)}</details>" if scans else "")))
    if f.get("stories"):
        body.append(section("What the reported clients did", '<p class="muted">"Changed" is a call that worked and may write '
                            "data. A read that worked may still be of a public page.</p>" + "".join(map(story_block, f["stories"]))))
    omitted = f'<p class="muted">{f["omitted"]} weaker signals are not listed.</p>' if f["omitted"] else ""
    body.append(section("Evidence", "".join(evidence_block(e) for e in f["evidence"]) + omitted
                        or '<p class="empty">No signal found in the period.</p>'))
    if hypotheses and hypotheses.get("hypotheses"):
        inner = "".join(
            f"<h3>{html.escape(h['title'])}</h3><p>{html.escape(str(h.get('reasoning') or ''))}</p>"
            f'<p class="muted">For: {html.escape(", ".join(h.get("for") or []) or "none")} · '
            f'Against: {html.escape(", ".join(h.get("against") or []) or "none")}</p>' for h in hypotheses["hypotheses"])
        body.append(section("Hypotheses", '<p class="muted">Written by an AI assistant from the evidence above. '
                            "The verdict does not depend on them.</p>" + inner))
    body.append(section("Timeline", timeline_svg(f["timeline"])))
    if hypotheses and hypotheses.get("next_steps"):
        body.append(section("Next steps", bullets(
            [s["text"] + (f" ({', '.join(s['evidence'])})" if s.get("evidence") else "") for s in hypotheses["next_steps"]])))
    ident = table(["Identity", "Field", "Events", "Share"],
                  [(i["identity"], i["field"], i["events"], f"{i['share']:.0%}") for i in f["identification"]])
    if f["forwarded"]:
        ident += ('<p class="muted">Some addresses come from a forwarding header: the last public one is used, since a '
                 "client can forge the others. Behind a CDN that may be the CDN; map its client address field with --map.</p>")
    body.append(section("How clients were identified", ident))
    cov = f["coverage"]
    files = table(["File", "Source", "Records", "Events", "Unreadable", "Out of period", "Merged", "From", "To"], [
        (c["file"], ", ".join(c["sources"]), c["records"], c["events"], c["unread"], c["outside"], c["merged"], c["from"], c["to"])
        for c in cov["files"]])
    notes = bullets(cov["notes"]) if cov["notes"] else '<p class="muted">No gap found in the data.</p>'
    notes += bullets(cov["remarks"]) if cov.get("remarks") else ""
    compared = "Compared with a normal period." if cov["baseline"] else "Not compared with a normal period."
    if f.get("checks"):
        body.append(section("What was checked", table(["Attack", "Result", "Why"], [
            (c["label"], c["state"], c["why"]) for c in f["checks"]])))
    body.append(section("Coverage and gaps", f'{notes}{files}<p class="muted">{compared}</p>'))
    items = [["Evidence", f"{e['signal']} {e['client']} {e['measured']}"] for e in f["evidence"]]
    sub = f"{f['period']['from']} to {f['period']['to']} · {f['period']['events']} events · created {f['created']}"
    return page(f["title"], sub, "".join(body), items,
                "Generated by octopus investigate. " + ("" if origins else "Clients appear under pseudonyms. ") + " Counts, evidence and the verdict are "
                "computed from the logs, without AI.")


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
    ap.add_argument("--mode", choices=["state", "roadmap", "investigation"], required=True)
    ap.add_argument("--hypotheses")
    ap.add_argument("--origins")
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--include-political-risk", action="store_true")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as fh:
        text = fh.read()
    if args.mode == "state":
        out, after = render_state(text, args.include_political_risk)
    elif args.mode == "roadmap":
        out, after = render_roadmap(text)
    else:
        hypotheses = None
        if args.hypotheses:
            with open(args.hypotheses, encoding="utf-8") as fh:
                hypotheses = json.load(fh)
        origins = None
        if args.origins:
            with open(args.origins, encoding="utf-8") as fh:
                origins = json.load(fh)
        out, after = render_investigation(json.loads(text), hypotheses, origins)

    before = previous_items(args.out)
    # Write beside the target and swap it in: a link at the output path is
    # replaced, never followed.
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(args.out)), prefix=".status-page-")
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(out)
    os.chmod(tmp, 0o600 if args.mode == "investigation" else 0o644)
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
