---
name: impact-report
description: (Octopus) Impact report — commits, assistant co-authorship, PRs, reviews and session activity (metadata only) over a window.
---

# /octopus:impact-report

## Purpose

Answer "what is the team's assistant usage shipping?" from what git, gh and local transcripts record, naming every source it could not read. Reports go to user config, never a repo.

## Usage

```
/octopus:impact-report [--since week|month|quarter|<N>d] [--repo <path>]... [--author <email>] [--project <name>]
```

Invoke the `impact-report` skill, which wraps `octopus impact`. See `skills/impact-report/SKILL.md` for
the sources, the privacy rule and the narration.
