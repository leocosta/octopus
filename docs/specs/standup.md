# Spec: standup

## Metadata

| Field | Value |
|---|---|
| **Date** | 2026-11-29 |
| **Author** | Leonardo Costa |
| **Status** | Implemented |
| **RFC** | N/A |
| **Roadmap** | RM-197 (Cluster 38) |
| **Research** | [2026-11-29-anthropic-reference-repos](../research/2026-11-29-anthropic-reference-repos.md) |

## Problem Statement

A lead across several repos spends standup reconstructing state the tools
already hold: what merged, what is still open, what is stuck on review or a red
build. The reference implementation (`knowledge-work-plugins/engineering`
`standup`) is a Cowork/Claude plugin; Octopus needs the same capability in
every assistant it delivers to.

## Goals

1. A done / in progress / awaiting review / blocked digest since the last
   standup, for one person or the whole team, across one or more repos.
2. Assistant-agnostic: the evidence is collected by `octopus standup`; the
   skill only narrates.
3. Never report a source it cannot read as empty.

## Non-Goals

- Ticket-tracker integration (Jira/Linear) — git, PRs and the roadmap only.
- Scheduling — hosted by `/schedule` or `/loop`.
- Planning "today" — the digest reports in-progress work, it does not invent plans.

## Design

- `cli/lib/standup.sh` (entry) + `cli/lib/standup-lib.sh` (core). Output lines:
  `section|actor|ref|detail`, section ∈ done, in-progress, awaiting-review,
  blocked, status.
- **git:** commits in the window (`repo@sha`); local branches not merged into
  HEAD with commits in the window (`repo:branch`).
- **gh (optional):** open PRs classified by failing checks / changes requested
  (blocked), draft (in-progress), otherwise awaiting-review; PRs merged in the
  window (done). Unusable gh → `status|-|repo|unavailable:gh`.
- **roadmap:** `### RM-NNN` blocks with `- **Status:** blocked`.
- **Identity:** default = `git config user.email` + gh `@me`; `--author` sets the
  git author and requires `--login` for PRs (an email is not a login) —
  otherwise `unavailable:gh-login`; `--team` = everyone.
- **Watermark:** per repo+actor under `~/.config/octopus/standup-state`; the
  default run advances it, except after a failed PR query
  (`unavailable:gh-query`), so those PRs stay in the next window. A PR source
  that is not set up (`unavailable:gh`, `unavailable:gh-login`) does not hold
  it, or the window would never move. `--since` never moves it. First run:
  last 24 hours.

## Testing Strategy

`tests/test_standup.sh` — temp git repos with two authors, a stub `gh`
returning already-filtered lines, branch and roadmap fixtures, watermark
isolation via `SU_STATE_DIR`, plus structural checks on the SKILL.md, bundle
registration and site docs.

## Risks

- `git --since` is inclusive: a commit in the same second as the previous run
  reappears once. Accepted.
- GNU `date -d` is required, as in the rest of the CLI.

## Changelog

- 2026-11-29 — implemented.
