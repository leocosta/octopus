---
name: standup
model: haiku
description: >
  Standup digest (done / in progress / awaiting review / blocked) since the last
  standup, for you or the team, from git, PRs and roadmap items. Narrates the
  octopus standup core, grounded to refs.
triggers:
  keywords: ["standup", "stand-up", "daily update", "what did I do yesterday", "yesterday today blockers"]
  tools: []
---

# /octopus:standup

## Purpose

A lead across several repos spends standup reconstructing state the tools
already hold: what merged, what is still open, what is stuck on review or a
red build. `octopus standup` collects it deterministically; this skill turns
it into a short yesterday / today / blockers update.

## Invocation

```
/octopus:standup [--team] [--author <email|name>] [--login <gh-login>] [--since <window>] [--repo <path>]...
```

- default — **you**: your `git config user.email` for commits, `@me` for PRs.
- `--team` — everyone in the repo(s).
- `--author` — someone else's commits. A git email is not a GitHub login, so
  add `--login <gh-login>` to include their PRs.
- `--since <window>` — e.g. `"3 days"` after a weekend; does **not** move the watermark.
- `--repo <path>` — repeatable; default is the current repo.

Run the core directly with `octopus standup …` — the same command works from
Claude Code, Codex, Copilot, Gemini or OpenCode.

## What the core emits

One line per finding: `section|actor|ref|detail`.

| Section | Source |
|---|---|
| `done` | commits in the window (`repo@sha`) and PRs merged in it (`repo#N`) |
| `in-progress` | draft PRs; local branches with unmerged commits (`repo:branch`) |
| `awaiting-review` | open, non-draft PRs with no blocking state |
| `blocked` | PRs with changes requested or failing checks; roadmap items with `Status: blocked` (`repo:RM-NNN`) |
| `status` | `ok` or `unavailable:<reason>` per repo |

## Narrate

1. Run `octopus standup` with the user's flags.
2. Group by actor (team mode) and write **Done / Today / Blockers**. "Today"
   is what is in progress or awaiting review — do not invent plans.
3. Lead with blockers when there are any.
4. Keep it short: one line per item, merged duplicates (a PR and its commits
   are one item).

## Grounding

Every line **must cite its ref** (`repo#12`, `repo@abc1234`, `repo:RM-042`) and
say nothing the core did not emit — the audit-grounding discipline. A
`status|…|unavailable:<reason>` line is reported as such ("PR state
unavailable: gh not authenticated") and **never** narrated as "nothing in
review": absence of evidence is not zero.

## Narration runs on the cheapest model tier

The collection already happened in bash. Run the narration on the **cheapest
model** (Claude: `--model haiku`; other assistants: their cheapest tier).

## Cadence

One run per invocation. Repetition is hosted by `/schedule` or `/loop`, never
by the skill. The per-repo, per-actor watermark (user-scoped, under
`~/.config/octopus/standup-state`) makes each default run start where the last
one ended. A run whose PR query failed does not move it, so those PRs stay in
the next run's window; a PR source that is not set up (no gh, no `--login`)
does not hold it, so the window never gets stuck.

## Related

- `knowledge-briefing` — the same deterministic-core + narration shape, over
  knowledge roots instead of code activity.
- `impact-report` — the long-window view of the same activity.
