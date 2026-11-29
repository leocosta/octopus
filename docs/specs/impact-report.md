# Spec: impact-report

## Metadata

| Field | Value |
|---|---|
| **Date** | 2026-11-29 |
| **Author** | Leonardo Costa |
| **Status** | Implemented |
| **RFC** | N/A |
| **Roadmap** | RM-198 (Cluster 38) |
| **Research** | [2026-11-29-anthropic-reference-repos](../research/2026-11-29-anthropic-reference-repos.md) |

## Problem Statement

"What is all this assistant usage actually shipping?" comes up when rolling
Octopus out to a team. The reference (`receipts`) reads Claude Code transcripts
only and runs only as a Claude Code plugin. Octopus needs an answer that counts
work done with any assistant.

## Goals

1. Commits, lines, assistant co-authorship, PRs opened/merged and reviews given
   over a window, per repo — from evidence every assistant leaves (git, gh).
2. Session activity from local transcripts where an adapter exists (Claude
   Code, Codex), metadata only.
3. Unreadable sources reported as unavailable, never as zero.

## Non-Goals

- Productivity scores, hour estimates or rankings.
- Team aggregation across people (v1 is per author).
- Adapters for Gemini, Copilot and OpenCode (reported `unavailable:no-adapter`).

## Design

- `cli/lib/impact.sh` (entry) + `cli/lib/impact-lib.sh` (git/gh core) +
  `cli/lib/impact.py` (session adapters and renderer, `python3 -I`).
- **Lines:** `metric|<source>|<scope>|<key>|<value>`,
  `status|<source>|<scope>|<state>`.
- **git:** `--no-merges --author`; numstat lines; co-authorship from
  `%(trailers:key=Co-authored-by)` matched against a per-assistant pattern
  table (a commit counts once per assistant).
- **gh:** `pr list --author @me` created/merged in the window; reviews via
  `reviewed-by:@me -author:@me`. Each query stands alone: a failed one is
  left out and reported `unavailable:gh-query:<metric>`, never as 0. The
  Summary tiles follow the same rule: `—` when no repo could read a metric,
  `≥N` when only some could.
- **Session scan** runs in the background alongside the repo walks; if the
  adapter exits non-zero the report carries `status|sessions|*|unavailable:adapter-error`.
  A store directory that does not exist means the assistant is not used on
  that machine and is left out.
- **Sessions:** Claude — `~/.claude/projects/*/*.jsonl`, prompts = non-meta
  `user` entries with text and no `tool_result`; Codex —
  `~/.codex/sessions/**/rollout-*.jsonl`, project from `session_meta.cwd`,
  prompts = `event_msg/user_message`. Only timestamps, cwd and entry kinds are
  read into the result; files older than the window are skipped by mtime.
- **Output:** markdown + self-contained HTML in `~/.config/octopus/impact/`,
  with notes on what does not sum and which sources were unavailable.

## Testing Strategy

`tests/test_impact.sh` — fixture repo with Claude and Codex co-authored
commits, fixture transcripts containing a secret marker (asserted absent from
stdout, markdown and HTML), tool-result/meta/injected entries that must not
count, an out-of-window session, a store without adapter, gh absent, and
skill/docs structure.

## Risks

- Transcript formats are private to each assistant and can change; adapters
  skip unparseable lines and the report would show fewer sessions, not wrong
  text.

## Changelog

- 2026-11-29 — implemented.
