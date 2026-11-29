---
name: incident-response
description: >
  Run an incident from triage to blameless postmortem on an append-only
  record (octopus incident): severity, roles, updates, postmortem, action
  items proposed to the roadmap.
triggers:
  keywords: ["incident", "production is down", "outage", "sev1", "sev2", "postmortem", "post-mortem", "we have an incident"]
  tools: []
---

# /octopus:incident-response

## Overview

Incidents are where a team learns the most and records the least. This skill
runs the human side — severity, roles, communication, the blameless
postmortem — while `octopus incident` keeps the facts that must not drift:
the incident id, UTC timestamps, status transitions and an append-only
timeline. The model never writes a timestamp or edits a past timeline entry.

## Invocation

```
/octopus:incident-response new "<what is happening>"
/octopus:incident-response update "<what changed>"
/octopus:incident-response postmortem
```

The core behind it, the same in every assistant:

```
octopus incident new "<title>" --sev SEV1..4 [--ic <name>] [--comms <name>] [--private]
octopus incident update "<note>" [--status open|mitigated|monitoring] [--id <id>]
octopus incident close ["<note>"] [--id <id>]
octopus incident postmortem [--id <id>]
octopus incident list [--all]
```

Records live in `docs/incidents/<date>-<slug>/` (`meta.yml`, `timeline.md`,
`postmortem.md`) so the team learns from them. A **security** incident, or
anything that must not land in the repo, uses `--private` (user-scoped,
outside any repo) — and its write-ups follow the neutral-text rule: no
vulnerability details in commits, PRs or changelogs.

## Protocol

### 1. Triage (`new`)

Ask only what changes the response: what is broken, who is affected, since
when, is it getting worse. Propose a severity and let the user confirm it:

| Sev | Meaning |
|---|---|
| SEV1 | Core flow down or data at risk for many users — all hands |
| SEV2 | Major degradation or a key flow down for a subset |
| SEV3 | Partial impact with a workaround |
| SEV4 | Minor; no customer-visible impact |

Name an incident commander and a comms owner (`--ic`, `--comms`), then run
`octopus incident new`. Suggest the first mitigation (roll back, feature-flag
off, scale) before root-causing.

### 2. During (`update`)

Each meaningful change is one `octopus incident update` — what was tried,
what was observed, decisions. Move `--status` to `mitigated` or `monitoring`
as it happens. Draft the stakeholder update (impact, current status, next
update time) from the timeline only. When it is over, `octopus incident close`.

### 3. Postmortem

Run `octopus incident postmortem`: it scaffolds `postmortem.md` with the
facts already filled (severity, opened/resolved, duration, the full
timeline). Then fill the sections with the user — summary, impact, root
cause, what went well, what went poorly, where we got lucky. **Blameless:**
describe what the system and process allowed, never who slipped. Every claim
cites a timeline entry or a source; an inference is marked as one.

### 4. Close the loop

- **Action items → roadmap.** Draft each as an `### RM-NNN — <title>` block
  (next free id, `Status: proposed`) and **show it; write to
  `docs/roadmap.md` only after the user confirms**. Record the id in the
  postmortem's "Tracked as" column.
- **Non-obvious causes → `knowledge/`.** A cause a future engineer would not
  guess goes into the knowledge base, as the `debug` skill's "document the
  non-obvious cause" step does.
- **The fix itself → `/octopus:debug`** (reproduce, regression test, fix).

## Anti-Patterns

- Writing timestamps or rewriting timeline entries by hand — the core owns them.
- Root-causing before mitigating on a SEV1/SEV2.
- Naming a person as the cause in the postmortem.
- Writing roadmap items without confirmation.
- Putting security-incident details in the repo — use `--private`.

## Integration with Other Skills

- `debug` — the fix, with a regression test.
- `standup` — open incidents show up through their PRs and blocked items.
- `continuous-learning` / `review-proposals` — when a postmortem shows a
  recurring pattern, turn it into a rule candidate.
