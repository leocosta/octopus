---
name: status-page
description: (Octopus) Render a consigliere project/context or the roadmap as one self-contained, shareable HTML page, regenerated in place.
---

# /octopus:status-page

## Purpose

Give stakeholders who do not run an assistant a page they can open: blockers, actions, decisions and the system map, each traced to its source. Political risk is opt-in; state pages stay inside the consigliere workspace.

## Usage

```
/octopus:status-page (--project <name> | --context <path> | --roadmap) [--include-political-risk]
```

Invoke the `status-page` skill, which wraps `octopus status-page`. See `skills/status-page/SKILL.md` for
the modes, the write-guard and the change summary.
