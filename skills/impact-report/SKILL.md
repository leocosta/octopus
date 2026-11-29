---
name: impact-report
model: haiku
description: >
  Grounded impact report over a window: commits, assistant co-authorship,
  PRs, reviews and session activity (metadata only), from the octopus impact
  core. Written to user config, never a repo.
triggers:
  keywords: ["impact report", "receipts", "what did I ship", "usage report", "what is the assistant buying", "my impact"]
  tools: []
---

# /octopus:impact-report

## Purpose

Rolling Octopus out to a team raises one question sooner or later: *what is
this actually getting us?* Anecdotes do not answer it. This skill answers
with what the tools recorded — over a window, per repo and per assistant —
and states plainly what it could not see.

## Invocation

```
/octopus:impact-report [--since week|month|quarter|<N>d] [--repo <path>]... [--author <email>] [--project <name>] [--no-sessions]
```

The core is `octopus impact …`, the same in Claude Code, Codex, Copilot,
Gemini or OpenCode. Default window: 30 days; default author: your
`git config user.email`; default repo: the current one.

## Sources, in order of trust

| Source | What it gives | When unavailable |
|---|---|---|
| git | commits, `+`/`-` lines, co-authorship per assistant from `Co-Authored-By` trailers | `unavailable:not-a-repo` |
| gh | PRs opened, PRs merged, reviews given | `unavailable:gh` |
| Claude Code transcripts | sessions, prompts, active days, per project | store absent → not listed |
| Codex transcripts | same | store absent → not listed |
| Gemini / Copilot / OpenCode | — | `unavailable:no-adapter` |

## Privacy — metadata only

Session adapters read **metadata only**: timestamps, working directory and the
kind of each entry. Message text is never printed, stored or rendered — the
report says *how much*, never *what*. Reports are written to
`~/.config/octopus/impact/` and never into a repo. Do not paste transcript
content into the narration either.

## Narrate

1. Run `octopus impact` with the user's flags; it prints the metric lines and
   then `report|md|<path>` / `report|html|<path>`.
2. Write a short summary: what shipped (commits, merged PRs), how much of it
   was assistant co-authored, where the session time went (top projects by
   share), and sessions with no matching commits (research, investigation).
3. Name every `unavailable:<reason>` source explicitly — "PR data
   unavailable: gh not authenticated" — and **never** turn it into a zero.
4. Give both report paths.

## Grounding

Every number in the narration comes from a `metric|…` line, unchanged — the
audit-grounding discipline. Do not compute productivity ratios, estimate
hours or attribute value the data does not record; the columns do not sum
across assistants or repos, and the report says so.

## Narration runs on the cheapest model tier

The counting happened in the core. Narrate on the cheapest model (Claude:
`--model haiku`; other assistants: their cheapest tier).

## Related

- `standup` — the same activity, since yesterday.
- `audit-fleet` — adoption across repos, rather than output.
