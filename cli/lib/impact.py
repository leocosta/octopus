"""impact report helpers (RM-198) — session adapters + report renderer.

Stdlib only; run with `python3 -I`.

  impact.py sessions --since <epoch> [--project <name>]
      Read assistant session transcripts and emit metric lines. METADATA ONLY:
      timestamps, working directory, entry kinds. Message text is never
      printed, stored or rendered — the report says how much, never what.

  impact.py render --out-dir <dir> --from <date> --to <date> --who <label>
      Read the full line stream (git, gh, sessions) on stdin and write a
      markdown + a self-contained HTML report. Prints `report|md|<path>` and
      `report|html|<path>`.

Line protocol (pipe-delimited):
  metric|<source>|<scope>|<key>|<value>     a number
  status|<source>|<scope>|<ok|unavailable:reason>
"""

import argparse
import datetime
import glob
import html
import json
import os
import sys

HOME = os.path.expanduser("~")
CLAUDE_DIR = os.environ.get("IM_CLAUDE_DIR", os.path.join(HOME, ".claude", "projects"))
CODEX_DIR = os.environ.get("IM_CODEX_DIR", os.path.join(HOME, ".codex", "sessions"))
# Assistants whose session store exists but has no adapter yet: reported, never zero.
NO_ADAPTER = {
    "gemini": os.environ.get("IM_GEMINI_DIR", os.path.join(HOME, ".gemini", "tmp")),
    "copilot": os.environ.get("IM_COPILOT_DIR", os.path.join(HOME, ".copilot", "session-state")),
    "opencode": os.environ.get("IM_OPENCODE_DIR", os.path.join(HOME, ".local", "share", "opencode")),
}


def ts(value):
    if not value:
        return None
    try:
        return datetime.datetime.fromisoformat(str(value).replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def day(epoch):
    return datetime.datetime.fromtimestamp(epoch, datetime.timezone.utc).date().isoformat()


def jsonl(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                try:
                    yield json.loads(line)
                except ValueError:
                    continue
    except OSError:
        return


def claude_is_prompt(entry):
    """A human prompt: a non-meta user entry whose content is text, not a tool result."""
    if entry.get("type") != "user" or entry.get("isMeta"):
        return False
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        return True
    if isinstance(content, list):
        kinds = {c.get("type") for c in content if isinstance(c, dict)}
        return "text" in kinds and "tool_result" not in kinds
    return False


def scan_claude(since):
    for path in glob.glob(os.path.join(CLAUDE_DIR, "*", "*.jsonl")):
        if os.path.getmtime(path) < since:
            continue
        project, prompts, days = None, 0, set()
        for e in jsonl(path):
            t = ts(e.get("timestamp"))
            if t is None or t < since:
                continue
            project = project or (os.path.basename(e["cwd"]) if e.get("cwd") else None)
            days.add(day(t))
            if claude_is_prompt(e):
                prompts += 1
        if days:
            yield project or "unknown", prompts, days


def scan_codex(since):
    for path in glob.glob(os.path.join(CODEX_DIR, "**", "rollout-*.jsonl"), recursive=True):
        if os.path.getmtime(path) < since:
            continue
        project, prompts, days = None, 0, set()
        for e in jsonl(path):
            payload = e.get("payload") or {}
            if e.get("type") == "session_meta" and payload.get("cwd"):
                project = os.path.basename(payload["cwd"])
            t = ts(e.get("timestamp"))
            if t is None or t < since:
                continue
            days.add(day(t))
            if e.get("type") == "event_msg" and payload.get("type") == "user_message":
                prompts += 1
        if days:
            yield project or "unknown", prompts, days


def sessions(args):
    for name, root, scan in (("claude", CLAUDE_DIR, scan_claude), ("codex", CODEX_DIR, scan_codex)):
        # No store means the assistant is not used on this machine: nothing to
        # count and nothing unreadable, so it is left out rather than reported.
        # A store that exists but cannot be read is a different case (see NO_ADAPTER).
        if not os.path.isdir(root):
            continue
        per, all_days = {}, set()
        for project, prompts, days in scan(args.since):
            if args.project and project != args.project:
                continue
            p = per.setdefault(project, [0, 0])
            p[0] += 1
            p[1] += prompts
            all_days |= days
        n = sum(s for s, _ in per.values())
        for project, (s, pr) in sorted(per.items()):
            print(f"metric|{name}|{project}|sessions|{s}")
            print(f"metric|{name}|{project}|prompts|{pr}")
        print(f"metric|{name}|*|active_days|{len(all_days)}")
        print(f"metric|{name}|*|sessions|{n}")
        print(f"status|{name}|*|ok")
    for name, root in NO_ADAPTER.items():
        if os.path.isdir(root):
            print(f"status|{name}|*|unavailable:no-adapter")


# --------------------------------------------------------------------------- render

CSS = """
:root{--bg:#f7f7f5;--fg:#1d1d1b;--muted:#6b6b66;--card:#fff;--line:#e4e4df}
@media (prefers-color-scheme: dark){:root{--bg:#141413;--fg:#ececea;--muted:#9c9c96;--card:#1d1d1b;--line:#2e2e2b}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.55 system-ui,-apple-system,Segoe UI,sans-serif}
main{max-width:900px;margin:0 auto;padding:32px 16px 64px}h1{font-size:26px;margin:0 0 4px}.sub{color:var(--muted);font-size:13px;margin:0}
.kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:12px;margin:20px 0}
.kpi{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:12px 14px}.kpi b{display:block;font-size:24px}.kpi span{color:var(--muted);font-size:12px}
section{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px 20px;margin-top:16px;overflow-x:auto}
h2{font-size:14px;text-transform:uppercase;letter-spacing:.04em;color:var(--muted);margin:0 0 8px}
table{width:100%;border-collapse:collapse;font-size:14px}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--line)}
th{color:var(--muted);font-size:12px;text-transform:uppercase}td.n{text-align:right;font-variant-numeric:tabular-nums}
ul.notes{color:var(--muted);font-size:13px;padding-left:18px}
"""


def parse_stream(lines):
    metrics, statuses = {}, []
    for raw in lines:
        parts = raw.rstrip("\n").split("|")
        if parts[0] == "metric" and len(parts) == 5:
            key = tuple(parts[1:4])
            try:
                metrics[key] = metrics.get(key, 0) + int(parts[4])
            except ValueError:
                continue
        elif parts[0] == "status" and len(parts) == 4:
            statuses.append((parts[1], parts[2], parts[3]))
    return metrics, statuses


def total(metrics, source, key):
    """Sum a metric over every scope of a source (the `*` rollup rows excluded)."""
    return sum(v for (s, sc, k), v in metrics.items() if s == source and k == key and sc != "*")


GH_KEYS = ("prs_opened", "prs_merged", "reviews")


def gh_missing(statuses):
    """{gh key: repos where it could not be read} — from unavailable:gh and gh-query:<keys>."""
    missing = {k: set() for k in GH_KEYS}
    for source, scope, state in statuses:
        if source != "gh" or state == "ok":
            continue
        keys = state.split("gh-query:", 1)[1].split(",") if "gh-query:" in state else GH_KEYS
        for k in keys:
            missing.setdefault(k, set()).add(scope)
    return missing


def tile(metrics, key, missing):
    """A summed gh tile that never turns 'unreadable' into 0: — when nothing was read, ≥N when partial."""
    if not missing.get(key):
        return total(metrics, "gh", key)
    if not any(s == "gh" and k == key for (s, _sc, k) in metrics):
        return "—"
    return f"≥{total(metrics, 'gh', key)}"


def build(metrics, statuses):
    repos = sorted({sc for (s, sc, _k) in metrics if s == "git"})
    assistants = sorted({k.split(":", 1)[1] for (s, _sc, k) in metrics if s == "git" and k.startswith("assisted:")})
    sess_sources = sorted({s for (s, _sc, _k) in metrics if s not in ("git", "gh")})
    unavailable = [(s, sc, st) for s, sc, st in statuses if st != "ok"]

    missing = gh_missing(statuses)
    commits = total(metrics, "git", "commits")
    assisted = sum(total(metrics, "git", f"assisted:{a}") for a in assistants)
    kpis = [
        ("commits", commits),
        ("assistant-co-authored commits", assisted),
        ("lines touched", total(metrics, "git", "lines_added") + total(metrics, "git", "lines_deleted")),
        ("PRs opened", tile(metrics, "prs_opened", missing)),
        ("PRs merged", tile(metrics, "prs_merged", missing)),
        ("reviews given", tile(metrics, "reviews", missing)),
    ]
    for s in sess_sources:
        kpis.append((f"{s} sessions", metrics.get((s, "*", "sessions"), 0)))
        kpis.append((f"{s} active days", metrics.get((s, "*", "active_days"), 0)))

    repo_rows = []
    for r in repos:
        row = [r, metrics.get(("git", r, "commits"), 0)]
        row += [metrics.get(("git", r, f"assisted:{a}"), 0) for a in assistants]
        row += [metrics.get(("git", r, "lines_added"), 0), metrics.get(("git", r, "lines_deleted"), 0),
                metrics.get(("gh", r, "prs_opened"), "—"), metrics.get(("gh", r, "prs_merged"), "—"), metrics.get(("gh", r, "reviews"), "—")]
        repo_rows.append(row)
    repo_head = ["repo", "commits"] + [f"co-authored: {a}" for a in assistants] + ["+lines", "-lines", "PRs opened", "PRs merged", "reviews"]

    sess_rows = []
    for s in sess_sources:
        projects = sorted({sc for (src, sc, k) in metrics if src == s and sc != "*"})
        n_all = metrics.get((s, "*", "sessions"), 0) or 1
        for p in projects:
            n = metrics.get((s, p, "sessions"), 0)
            sess_rows.append([s, p, n, metrics.get((s, p, "prompts"), 0), f"{round(100 * n / n_all)}%"])
    sess_head = ["assistant", "project", "sessions", "prompts", "share of sessions"]

    notes = [
        "Co-authored commits are a subset of commits, counted from Co-Authored-By trailers; a commit can name more than one assistant.",
        "Sessions and prompts come from local transcripts (metadata only — no message text is read into this report). Sessions in a directory that is not a repo (research, notes) appear here with no matching commits.",
        "Columns do not sum across assistants or repos: a session can span repos, and a PR can hold many commits.",
    ]
    notes += [f"{s}{'' if sc == '*' else ' / ' + sc}: {st} — not counted, not zero." for s, sc, st in unavailable]
    return kpis, (repo_head, repo_rows), (sess_head, sess_rows), notes


def md_table(head, rows):
    if not rows:
        return "_No data in the window._\n"
    out = "| " + " | ".join(head) + " |\n|" + "---|" * len(head) + "\n"
    return out + "".join("| " + " | ".join(str(c) for c in r) + " |\n" for r in rows)


def html_table(head, rows):
    if not rows:
        return "<p class=\"sub\">No data in the window.</p>"
    th = "".join(f"<th>{html.escape(h)}</th>" for h in head)
    def cell(c):
        cls = ' class="n"' if isinstance(c, int) else ""
        return f"<td{cls}>{html.escape(str(c))}</td>"
    body = "".join("<tr>" + "".join(cell(c) for c in r) + "</tr>" for r in rows)
    return f"<table><tr>{th}</tr>{body}</table>"


def render(args):
    metrics, statuses = parse_stream(sys.stdin)
    kpis, repos, sess, notes = build(metrics, statuses)
    title = f"Impact report — {args.who}"
    sub = f"{args.frm} → {args.to}"
    os.makedirs(args.out_dir, exist_ok=True)
    base = os.path.join(args.out_dir, f"impact-{args.frm}-{args.to}")

    md = [f"# {title}", "", sub, "", "## Summary", ""]
    md += [f"- **{v}** {k}" for k, v in kpis]
    md += ["", "## By repo", "", md_table(*repos), "## Assistant sessions", "", md_table(*sess), "## Notes", ""]
    md += [f"- {n}" for n in notes]
    with open(base + ".md", "w", encoding="utf-8") as fh:
        fh.write("\n".join(md) + "\n")

    kpi_html = "".join(f"<div class=\"kpi\"><b>{v}</b><span>{html.escape(k)}</span></div>" for k, v in kpis)
    notes_html = "".join(f"<li>{html.escape(n)}</li>" for n in notes)
    page = (
        "<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        f"<title>{html.escape(title)}</title><style>{CSS}</style></head><body><main>"
        f"<h1>{html.escape(title)}</h1><p class=\"sub\">{html.escape(sub)}</p>"
        f"<div class=\"kpis\">{kpi_html}</div>"
        f"<section><h2>By repo</h2>{html_table(*repos)}</section>"
        f"<section><h2>Assistant sessions</h2>{html_table(*sess)}</section>"
        f"<section><h2>Notes</h2><ul class=\"notes\">{notes_html}</ul></section>"
        "</main></body></html>\n"
    )
    with open(base + ".html", "w", encoding="utf-8") as fh:
        fh.write(page)
    print(f"report|md|{base}.md")
    print(f"report|html|{base}.html")


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("sessions")
    s.add_argument("--since", type=float, required=True)
    s.add_argument("--project", default="")
    r = sub.add_parser("render")
    r.add_argument("--out-dir", required=True)
    r.add_argument("--from", dest="frm", required=True)
    r.add_argument("--to", required=True)
    r.add_argument("--who", required=True)
    args = ap.parse_args()
    sessions(args) if args.cmd == "sessions" else render(args)


if __name__ == "__main__":
    sys.exit(main())
