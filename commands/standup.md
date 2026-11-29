---
name: standup
description: (Octopus) Standup digest — done, in progress, awaiting review, blocked — since the last standup, from git, PRs and the roadmap.
---

# /octopus:standup

## Purpose

Write the yesterday / today / blockers update from what git, the PRs and the roadmap already record — for you or the team, across one or more repos. Cadence is hosted by `/schedule` / `/loop`.

## Usage

```
/octopus:standup [--team] [--author <email|name>] [--login <gh-login>] [--since <window>] [--repo <path>]...
```

Invoke the `standup` skill, which wraps `octopus standup`. See `skills/standup/SKILL.md` for
the sections, identity rules, watermark and grounding.
