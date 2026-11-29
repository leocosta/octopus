---
name: incident-response
description: (Octopus) Run an incident from triage to blameless postmortem on an append-only record; action items proposed to the roadmap.
---

# /octopus:incident-response

## Purpose

Keep the record while the team works the problem — ids, UTC timeline and status written by the tool — then turn it into a blameless postmortem whose action items reach the roadmap (on confirmation) and whose non-obvious causes reach `knowledge/`.

## Usage

```
/octopus:incident-response new "<what is happening>" | update "<what changed>" | postmortem
```

Invoke the `incident-response` skill, which wraps `octopus incident`. See `skills/incident-response/SKILL.md` for
severity, roles, the phases and the close-the-loop rules.
