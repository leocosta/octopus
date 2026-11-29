# Spec: incident-response

## Metadata

| Field | Value |
|---|---|
| **Date** | 2026-11-29 |
| **Author** | Leonardo Costa |
| **Status** | Implemented |
| **RFC** | N/A |
| **Roadmap** | RM-196 (Cluster 38) |
| **Research** | [2026-11-29-anthropic-reference-repos](../research/2026-11-29-anthropic-reference-repos.md) |

## Problem Statement

Incidents are where a team learns the most and records the least. The
reference (`knowledge-work-plugins/engineering` `incident-response`) is a
generic Cowork plugin; Octopus needs the loop in every assistant and wired to
its roadmap, knowledge base and `debug` protocol.

## Goals

1. Triage → updates → resolution → blameless postmortem.
2. Facts that must not drift (ids, UTC timestamps, severity, status, timeline)
   are written by a deterministic core, never by the model.
3. Action items become proposed roadmap items; non-obvious causes reach
   `knowledge/`; the fix goes through `debug`.

## Non-Goals

- Paging, alerting or chat-ops integration.
- Writing to the roadmap without confirmation.

## Design

- `cli/lib/incident.sh` (entry) + `cli/lib/incident-lib.sh` (core);
  `skills/incident-response/templates/postmortem.md`.
- **Record:** `docs/incidents/<YYYY-MM-DD>-<slug>/` with `meta.yml` (free text
  double-quoted so it stays valid YAML), append-only `timeline.md`, and
  `postmortem.md`, anchored at the repo top level so every subdirectory sees
  the same records. `--private` → `~/.config/octopus/incidents/<repo>-<path
  checksum>/`, so two repos with the same name never share a store. The root
  must resolve inside the repo (or the private base); links on the path are
  refused.
- **Commands:** `new "<title>" --sev SEV1..4 [--ic] [--comms]`,
  `update "<note>" [--status open|mitigated|monitoring]`, `close ["<note>"]`,
  `postmortem`, `list [--all]`. Without `--id`, update/close act on the latest
  non-resolved incident; postmortem on the latest of any status.
- **Postmortem:** scaffolded once (never overwritten) with severity,
  opened/resolved, duration, commander and the full timeline; template values
  are passed as argv, never interpolated into code.
- **Skill:** severity table, roles, mitigation first, blameless writing,
  action items drafted as RM blocks and written only on confirmation.

## Testing Strategy

`tests/test_incident_response.sh` — full lifecycle in a temp repo: meta and UTC
format, severity and status validation, unique ids, append-only timeline,
resolved incidents refusing updates, path-traversal rejection, YAML validity
with quotes/colons, postmortem fill and no-overwrite, list filters, `--private`
isolation, skill structure and docs.

## Risks

- `docs/incidents/` is tracked by design (team learning); anything sensitive
  must use `--private`. The skill says so and the docs repeat it.

## Changelog

- 2026-11-29 — implemented.
