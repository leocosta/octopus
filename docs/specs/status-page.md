# Spec: status-page

## Metadata

| Field | Value |
|---|---|
| **Date** | 2026-11-29 |
| **Author** | Leonardo Costa |
| **Status** | Implemented |
| **RFC** | N/A |
| **Roadmap** | RM-199 (Cluster 38) |
| **Research** | [2026-11-29-anthropic-reference-repos](../research/2026-11-29-anthropic-reference-repos.md) |

## Problem Statement

`context-status` and `knowledge-briefing` answer in the terminal. A stakeholder
who does not run an assistant needs a page they can open. The reference
(`project-artifact`) publishes through Claude Code's Artifact tool, which needs
a claude.ai login and does not exist in other assistants.

## Goals

1. Render a consigliere project/context `state.md`, or `docs/roadmap.md`, into
   one self-contained HTML file anyone can open offline.
2. Regenerate in place and report what changed since the previous render.
3. Keep the consigliere write-guard and keep private material out by default.

## Non-Goals

- Hosting or publishing the page — it is a file; sharing is the user's choice.
- Editing the source state — strictly a render.

## Design

- `cli/lib/status-page.sh` (entry: resolution, write-guard) +
  `cli/lib/status-page-render.py` (stdlib renderer, run with `python3 -I`).
- **Sources:** `--project <p>` → `<ws>/projects/<p>/state.md`; `--context <path>`
  → `<ws>/contexts/<path>/state.md`; `--roadmap` → `docs/roadmap.md`.
- **Output:** `status.html` beside the state (inside the workspace), or
  `.octopus/status/roadmap.html` (self-gitignored, like `.octopus/reviews/`).
  `--out` for state modes must stay inside `consigliere.workspace`; targets with
  `..` are rejected. Roadmap mode's `--out` is unguarded on purpose — the
  source is already public in the repo — while the default
  `.octopus/status/` refuses a linked `.octopus/`.
- **Workspace:** `$CONSIGLIERE_WORKSPACE`, else `consigliere: workspace:` in the
  user `.octopus.yml`.
- **Page:** Blockers and Actions first, then Status by workstream, Decisions,
  System & area map; Political risk only with `--include-political-risk`. Inline
  CSS with light/dark, no scripts, no external assets; all source text
  `html.escape`d; `(src: …)` anchors kept.
- **Change summary:** the rendered item set is embedded as base64 JSON in a
  trailing comment; the next render prints `added|…`, `removed|…`,
  `unchanged|-|-` or `created|-|<n> items`, then `page|-|<path>`.

## Testing Strategy

`tests/test_status_page.sh` — fixture workspace with a project and a context:
escaping (`<script>` in a bullet), self-containment, section order, political
risk opt-in, change summary, write-guard and `..` rejection, unset workspace,
user-manifest resolution, roadmap mode and gitignore guard.

## Risks

- `state.md` drift from the six-section template renders as "Nothing
  recorded." rather than failing. Accepted; `digest-source` owns the format.

## Changelog

- 2026-11-29 — implemented.
