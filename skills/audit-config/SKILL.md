---
name: audit-config
model: haiku
description: >
  Pre-merge audit of the Octopus configuration surface (rules/, skills/,
  hooks/, commands/, bundles/): model-specific assumptions, stale dates,
  skills with no triggers, hooks untouched since the last model-family change,
  commands referencing deprecated paths, instructions written for older models. Severity-tiered report
  (block/warn/info) like audit-all. Quality bundle.
triggers:
  paths: ["rules/**/*.md", "skills/**/SKILL.md", "hooks/**/*.sh", "commands/**/*.md", "bundles/**/*.yml"]
  keywords: ["audit config", "config audit", "stale rules", "model drift"]
---

# Configuration Freshness Audit

## Overview

Octopus already audits the **code** (`audit-all` composes
`audit-security`, `audit-money`, `audit-tenant`, `audit-contracts`)
and the **plans** (`plan-backlog`). What was missing until now is an
audit of the **configuration surface itself** — the rules, skills,
hooks, commands, and bundles that shape how the agents behave.

Configuration ages differently from code. A rule written for an older
model can silently constrain a newer one. A skill without `triggers:`
becomes a phantom — present in the repo but never engaged. A hook that
predates a model-family change may enforce a discipline that no longer
applies. `audit-config` catches that drift early.

The skill is **read-only**. It produces a report; it never edits the
configuration. Fixes are the user's call, applied as separate commits.

## When to Engage

Engage when:

- Quarterly / semestral configuration review (the article's 3–6 month
  cadence)
- After a major model-family change (Sonnet → Opus, or a new version of the same tier) —
  rules calibrated for the prior family may now under- or over-shoot
- Performance plateaus after a model upgrade — the rules may be
  constraining the new model's capabilities
- Before opening a new cluster of work — start clean
- Triggered automatically on edits to `rules/`, `skills/`, `hooks/`,
  `commands/`, or `bundles/` (see `triggers:` frontmatter)

Do **not** engage when:

- The repo is brand-new (`octopus update` was run < 90 days ago) —
  there is nothing to age
- The user is in the middle of an active feature implementation —
  the audit produces noise that distracts from the immediate task

## Protocol

### Step 1 — Inventory the configuration surface

Walk these directories and list every file:

- `rules/**/*.md`
- `skills/**/SKILL.md` (and any `REFERENCE.md`)
- `hooks/**/*.sh` and `hooks/hooks.json`
- `commands/**/*.md`
- `bundles/**/*.yml`
- Agent instruction files and templates: `CLAUDE.md`, `AGENTS.md`,
  `GEMINI.md`, `agents/**/*.md`
- For Check 1 only: code and settings that choose a model, such as
  `cli/`, `scripts/`, and `.claude/settings.json`

Capture for each: path, last-modified date (via `git log -1 --format=%cd
-- <path>`), line count.

### Step 2 — Run the six checks

For each file, run the applicable checks. Severity guidance below.

**Check 1 — Model-specific assumptions** (severity: ⚠ warn)

Grep for any versioned model name, not a fixed list of old ones, so the
check does not itself go stale:

```bash
grep -rnIE 'claude-[a-z0-9]+-[0-9]|(Claude|Opus|Sonnet|Haiku|Fable) [0-9]|gpt-[0-9]|gemini-[0-9]' <paths>
```

Flag with the file path, the line, and the model named. Where the
consumer accepts a tier alias (`opus`, `sonnet`, `haiku`), suggest the
alias. Skip a pin that says why it is pinned, and test fixtures or
historical documents that only record a version.

**Check 2 — Stale date references** (severity: ℹ info, ⚠ warn after 9
months)

Grep for date patterns (`YYYY-MM`, `Q[1-4] 20\d\d`). For each match,
compute age. Info under 9 months, warn at 9+ months without a
follow-up comment naming a successor date.

**Check 3 — Skills without triggers and without invocation hints**
(severity: ⚠ warn)

For each `skills/<name>/SKILL.md`, parse the frontmatter. If there is
no `triggers:` field **and** the description does not contain any of
the routing cues (`pairs with`, `active by default`, `family`,
`triggers on`, `Use when`, `Active on`), flag — the skill is a phantom.

**Check 4 — Hooks untouched since a model-family change** (severity:
ℹ info)

For each `hooks/**/*.sh`, compare last-modified date to the date of
the most recent `claude-*` model-family entry in any tracked
configuration (heuristic: any file mentioning a new model name). If
the hook predates that date by more than 6 months, flag.

This check is heuristic — false positives are expected; treat as a
prompt to review, not a defect.

**Check 5 — Commands referencing deprecated paths** (severity: ⛔ block
if a `.gitignore` entry matches, else ⚠ warn)

For each `commands/**/*.md`, grep for paths referenced. For each
path, check whether it (a) still exists on disk, (b) is gitignored.
If it does not exist, warn. If it is gitignored, block — the command
references a path the user explicitly removed.

This check catches problems like the `docs/superpowers/plans/`
cleanup pattern that surfaced in the v1.49.x series.

**Check 6 — Instructions written for older models** (severity: ℹ info)

Newer models follow instructions more literally, so reinforcement added
for an older one can now over-steer. Look for:

- Emphasis used as pressure: `MUST`, `NEVER`, `ALWAYS`, `CRITICAL`,
  `IMPORTANT` on ordinary guidance
- Thinking prompts: "think step by step", "think hard", "think carefully"
- Approval stops triggered by size alone, such as a file count
- Style rules that drop grammar for brevity
- Two instruction files that disagree on the same point

Quote the line and say which behavior it may cause. Do not flag security
rules, hard gates, severity labels, or strings that tests or tools match
on. This is a prompt to review: change an instruction only when the
behavior is confirmed, and keep what still works.

### Step 3 — Produce the report

Output one section per severity. Within each, group by check, then
list affected files with the specific finding:

```
## ⛔ Block

### Commands referencing deprecated paths

- `commands/foo.md:42` — references `docs/old-thing/` which is gitignored

## ⚠ Warn

### Model-specific assumptions

- `rules/typescript/style.md:18` — names "Opus 3" as default model

### Skills without triggers or invocation hints

- `skills/example/SKILL.md` — no `triggers:` and no routing cue in
  description (capability statement only)

## ℹ Info

### Hooks untouched since the last model-family change

- `hooks/pre-tool-use/legacy.sh` — last modified 2025-09-12, before
  Claude 4.7 entry on 2026-04-15
```

### Step 4 — Suggest the next step, do not act

End the report with a one-line suggestion per finding category — for
example:

```
Next steps:
- ⛔ commands → update or remove the referenced paths in the affected
  commands
- ⚠ rules → either update the model name or remove the version pin
- ℹ instructions → confirm the behavior first; on Claude Code,
  `/claude-api prompt-audit` runs a deeper review
- ℹ hooks → manual review; if still relevant, touch the file with a
  comment dated today to clear the heuristic
```

Never auto-fix. Configuration is load-bearing; the user decides.

## Anti-Patterns

- Auto-fixing any finding — `audit-config` is read-only
- Treating Check 4 (untouched hooks) as a defect — it is a heuristic
  prompt for review, not a violation
- Producing the report without severities — a flat list is unusable
- Rewriting instructions because they are old — age is a reason to look,
  not a reason to change
- Running on every edit — the `triggers:` field handles selective
  engagement; do not invoke globally
- Flagging dates that have a "successor" comment naming a later
  follow-up date — those are intentional checkpoints, not staleness

## Integration with Other Skills

- **`audit-all`** — sibling composer. `audit-config` is **not** part
  of `audit-all` by default because its cadence is quarterly, not
  per-merge. Compose only when the user explicitly opts in
- **`plan-backlog`** — adjacent — both are periodic hygiene audits;
  `plan-backlog` covers `docs/plans/` and `docs/roadmap.md`,
  `audit-config` covers the configuration surface
- **`compress-skill`** — sometimes the right follow-up to a
  warn-level "skill description too vague" finding
- **`continuous-learning`** — when a finding recurs across audits,
  promote the underlying pattern to a tracked rule
## Model tier

This audit is mechanical — it pattern-matches a diff against a fixed
checklist, not deep reasoning. Run it on the **cheapest model tier**
(`--model haiku` / each assistant's cheapest). Reserve frontier models
for the `architect`/`dba`/`security` roles that adjudicate the findings
(RM-130).
