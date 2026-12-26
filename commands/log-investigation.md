---
name: log-investigation
description: (Octopus) Diagnose from exported logs whether a behaviour was an attack — evidence, verdict and an HTML report under pseudonyms.
---

# /octopus:log-investigation

## Purpose

Tell an attack from a busy client: exported logs from Loki, Axiom or Datadog go through deterministic detection, and the assistant adds hypotheses that must cite the evidence. The report names clients by pseudonym only.

## Usage

```
/octopus:log-investigation <exported file>... [what looked suspicious, and when]
```

Invoke the `log-investigation` skill, which wraps `octopus investigate`. See `skills/log-investigation/SKILL.md` for
the export queries, the protocol and the hand-off rules.
