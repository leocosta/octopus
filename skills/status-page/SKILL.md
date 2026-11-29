---
name: status-page
model: haiku
description: >
  Render a consigliere project/context state.md or the roadmap as one
  self-contained, shareable HTML page, regenerated in place with a change
  summary. Narrates the octopus status-page core.
triggers:
  keywords: ["status page", "status-page", "share the status", "project status page", "stakeholder page", "refresh the status page"]
  tools: []
---

# /octopus:status-page

## Purpose

`context-status` answers the manager in the terminal. A stakeholder who does
not run an assistant needs something they can **open**: the blockers, the
actions with owners, the decisions, each traced to its source. This skill
renders that page and keeps it current — the same file, regenerated in place.

## Invocation

```
/octopus:status-page --project <name> [--include-political-risk]
/octopus:status-page --context <path> [--include-political-risk]
/octopus:status-page --roadmap
```

Run the core directly with `octopus status-page …` — it is the same in Claude
Code, Codex, Copilot, Gemini or OpenCode.

## What it renders

| Mode | Source | Page |
|---|---|---|
| `--project` | `<workspace>/projects/<name>/state.md` | `status.html` beside it |
| `--context` | `<workspace>/contexts/<path>/state.md` | `status.html` beside it |
| `--roadmap` | `docs/roadmap.md` | `.octopus/status/roadmap.html` (self-gitignored) |

State pages lead with **Blockers** and **Actions**, then Status by workstream,
Decisions and the System & area map. Every item keeps its `(src: …)` anchor.
The page is one file: inline CSS, light and dark, no scripts, no external
assets, all source text HTML-escaped.

## Political risk is opt-in

The page exists to be shared, and the Political risk section is the manager's
private read. It is **left out by default**; pass `--include-political-risk`
only for a page that stays with the manager. Ask before adding it.

## Write-guard

State modes follow the consigliere-bootstrap **write-guard**: the page is
written only inside `consigliere.workspace`, and `--out` outside it is
refused. Roadmap mode's `--out` is deliberately unguarded: the roadmap is
already public in the repo, so there is nothing to keep in. If the workspace is unset, point the user at
`/octopus:consigliere-bootstrap`; if the node has no `state.md`, at
`/octopus:digest-source`.

## Report the change

The core prints one line per change since the previous render —
`added|<section>|<item>`, `removed|<section>|<item>`, `unchanged|-|-`, or
`created|-|<n> items` — then `page|-|<path>`. Narrate that summary in a few
lines, grounded to those lines only, and give the path. Never restate the
page's content beyond what changed.

## Narration runs on the cheapest model tier

Rendering happened in the core. Summarize on the cheapest model
(Claude: `--model haiku`; other assistants: their cheapest tier).

## Related

- `context-status` — the read-only, in-terminal answer over the same state.
- `digest-source` — writes the `state.md` this page renders.
- `knowledge-briefing` — what changed, on a cadence; pair it with a
  `/schedule` that refreshes the page.
