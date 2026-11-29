# Roadmap

This file is the project backlog — ideas that need team discussion
before becoming a spec.

## Two valid entry paths

1. **Roadmap-first** — for ideas that benefit from async brainstorm
   or team validation. Run `/octopus:doc-research <slug>` to produce
   a research doc + new RM entry. The RM graduates to a Spec or RFC
   when work begins; when that happens, update the item's status to
   "in progress" and link the new document.

2. **Spec-first** — for work that already came out of a synchronous
   brainstorm (e.g. the `superpowers:brainstorming` skill) with a
   clear rationale and scope. Create the spec directly via
   `/octopus:doc-spec <slug>` — no RM needed. The spec itself
   carries the "why" and links from the CHANGELOG entry keep the
   history visible.

Use spec-first when the brainstorm already happened; use
roadmap-first when the idea still needs shaping.

---

## Backlog

### Cluster 1 — Reduce tokens loaded per session

_RM-022 complete. No open items._

### Cluster 2 — Reduce LLM calls

_RM-025 and RM-026 complete. No open items._

### Cluster 3 — Accelerate workflow

_RM-027 and RM-029 complete. No open items._

### Cluster 4 — Implementation practices

_RM-030, RM-031, RM-032, and RM-033 complete. No open items._

### Cluster 5 — Superpowers parity (self-sufficient Octopus)

_RM-035, RM-036, RM-037 complete. The design → plan → execute loop ships inside Octopus._

### Cluster 6 — Local agent orchestration

_RM-044 complete. `octopus control` shipped in v1.23.0._

### Cluster 7 — End-to-end pipeline runner

_RM-053 complete. `octopus run` shipped in v1.25.0._

### Cluster 8 — Control & Run UX Overhaul

_RM-054 complete. `octopus ask` shipped in v1.26.0._

### Cluster 9 — Agent Reply (bidirectional interaction)

_RM-055 complete. Agent reply via `--resume` shipped in v1.27.0._

### Cluster 10 — Octopus Control UX & completeness

_RM-045..052 complete. All 8 gaps from the first real-use analysis resolved in PR #92._

### Cluster 11 — Control reliability & ergonomics

_RM-057..063 complete. Shipped in v1.31.0._

### Cluster 12 — Frontend and fullstack bundles

_RM-065 and RM-066 complete. `frontend` and `fullstack` bundles shipped together._

### Cluster 13 — Rules override consistency & formatter hooks

_RM-067..074 complete. Workspace → personal → project rule layering and bundle-aware formatter hooks shipped._

### Cluster 14 — Engineering process skills

_RM-075..084 complete. Shipped across v1.45.0 → v1.49.0 (`doc-align`, `test-tdd`, `refactor-deepen`, `map-system`, `triage-issues`, `doc-prd`, `prototype`, `context-handoff`, `scaffold-skill`, `interview`)._

### Cluster 15 — Claude Code in large codebases (article-parity)

_RM-085..087 complete. Shipped across v1.50.0 → v1.51.0 (`doc-subcontext`, knowledge-update Stop hook, `audit-config`)._

#### Parked (Tier B) — not roadmapped

- **LSP integration** — the article calls out language-server
  symbol navigation as a critical practice for typed languages.
  High value, high effort (probably needs an MCP server wrapping
  language servers per stack). **Acknowledged but not roadmapped**
  pending explicit demand. When demand arrives, open as a
  dedicated planning round.
- **`.claudeignore` template** — small surface; `permissions.deny`
  in settings covers most cases today. Revisit if a user reports
  the gap.
- **Per-subdirectory test/lint commands** — `auto-format.sh`
  already scopes by file path; full-suite test timeouts haven't
  been reported. Revisit if monorepos start hitting it.

### Cluster 16 — Manager multiplier / engineering leadership

_**Complete on `feat/standards-lookup`** — all of RM-089…096 + RM-098 implemented and committed (pending merge/release). Seeds from [research](research/2026-05-30-manager-multiplier.md): extend Octopus so a tech manager can standardize and raise the team's bar across 6+ repos without being the bottleneck._

| RM | Item | Theme |
|----|------|-------|
| RM-089 | `mentor` role — coaching review persona that teaches the *why* | pedagogy |
| RM-090 | `onboarding` skill — ramp a new engineer onto standards + codebase + workflow | pedagogy |
| RM-091 | `definition-of-done` skill + artifact — first-class team DoD | pedagogy |
| RM-092 | `standards` self-serve lookup — "what's our standard for X / why" | pedagogy |
| RM-093 | Team-level `continuous-learning` — recurring PR feedback → rule candidates | knowledge loop |
| RM-094 | `audit-fleet` — cross-repo adoption + drift audit | cross-repo |
| RM-095 | Fleet bootstrap — bulk-apply a standard `.octopus.yml` across repos | cross-repo |
| RM-096 | `tech-lead` bundle — composes the manager kit | bundle |
| RM-098 | `map-system --save` — themed self-contained HTML deck of the repo (overview, business insights, diagrams, API contracts) via frontend-design + launch-release themes; RM-090 depends on it | pedagogy |

---

### Cluster 17 — Consigliere / manager knowledge workspace

_All items **proposed** (added 2026-05-31). Seeds from [research](research/2026-05-31-consigliere-workspace.md): a private `manager-workspace` where a manager digests diverse inputs (Slack, Meet transcripts, Jira, Confluence) into living, grounded memory organized by perennial **contexts** (tree) and cross-cutting **projects**. Where Cluster 16 multiplies the **team**, Cluster 17 multiplies the **manager themselves** — a personal chief-of-staff (`consigliere`). Reuses `audit-grounding` (RM-088) for strict grounding and the continuous-learning pattern for the heuristics loop. Build order: RM-099 → RM-100/101 → RM-102/103; RM-104 is an independent enabler._

| RM | Item | Theme |
|----|------|-------|
| RM-099 | `consigliere` workspace scaffold + bundle — `manager-workspace` layout (sources/contexts/projects/people), `state/journal/playbook` trio convention, `meta.yml` schema, operating README, bundle registration | foundation |
| RM-100 | `digest-source` skill — multi-modal capture (text/PDF/Jira) → immutable snapshot in `sources/` → infer→confirm→preview→write with fan-out pointers; grounded 6-field extraction (status, blockers+owner, decisions, system map, actions+owners, political risk) reusing `audit-grounding` | capture |
| RM-101 | `consigliere` role — the lens/voice: political-risk reading, push/pull application of the playbook, "thinks like you"; the fundamental piece | role |
| RM-102 | `context-status` skill — natural-language consult over materialized state ("how's payments? what's blocked?") | consult |
| RM-103 | `playbook-review` skill + learning loop — seed + capture heuristics from digests, promote to `playbook.md` (reuses continuous-learning / review-proposals) | knowledge loop |
| RM-104 | Atlassian MCP integration — Confluence read + richer Jira; fallback export-PDF until present | integration |

_The workspace's proactive / cross-node / maintenance layer is **not** consigliere-specific — those are operations over any linked markdown tree. They live in **Cluster 19** (knowledge-root operations); the consigliere is one registered root + lens profile (RM-110)._

_Architecture decisions: artifacts generic-in-Octopus + data-in-private-workspace ([ADR-007](adr/007-consigliere-artifact-location.md)); `consigliere` as a separate bundle ([ADR-008](adr/008-consigliere-bundle-separation.md)). Still open → settle in RM-103 spec: playbook scope (per-context vs central)._

---

### Cluster 18 — Release-flow guardrails

_Proposed (added 2026-05-31). Seeded by a real incident on a downstream project: `chore(release): vX.Y.Z` was committed on `develop` before the `develop` → `main` PR merged, leaving the tag unreachable from `main`. The consumer project's runbook teaches the correct order, but that is documentation-level defence. A programmatic guardrail inside Octopus is missing._

| RM | Item | Theme |
|----|------|-------|
| RM-105 | Pre-push hook that rejects `git push --tags` when a release tag (`v*` by default) is not reachable from the main branch (`main` by default). Configurable via `.octopus.yml` (default branch and tag pattern). Explicit bypass via env var for emergencies. Pairs with the consumer runbook as the programmatic layer | hooks |

---

### Cluster 19 — Knowledge-root operations (briefing / synthesize / hygiene)

_Proposed (added 2026-05-31). Seeds from [research](research/2026-05-31-knowledge-root-operations.md): "summarize a base on a cadence", "surface connections that cross nodes", and "audit staleness/orphans/archive" are operations over **any linked markdown tree**, not a manager-specific need. Octopus already has four such roots (`docs/`, the standards set, auto-memory, the consigliere workspace) and already does fragments of this in `plan-backlog-hygiene` / `audit-config` / `doc-align`. One generic engine parameterized by a **knowledge root** replaces that fragmentation; the consigliere becomes one root + lens profile. Build order: RM-106 → RM-107/108/109 (independent) → RM-110._

_**Status: Cluster 19 complete** — RM-106 (#120), RM-107 (#123), RM-108 (#126), RM-109 (#128), RM-110 (#130) all shipped. The knowledge-root engines (`octopus kr`/`hygiene`/`synthesize`/`briefing`/`lens`) operate over any linked markdown tree; the consigliere is one registered root + opus lens profile._

| RM | Item | Theme |
|----|------|-------|
| RM-106 | knowledge-root abstraction — config-declared registry: each root declares path, link convention (`relative` / `[[ ]]` / fan-out / none), archive dir, staleness threshold, optional lens profile, optional read-only source adapter (e.g. Obsidian vault, mirroring `consigliere-connect-atlassian`). Built-in roots: `docs/`, standards set, auto-memory, consigliere workspace. Solves: stops the three engines from each re-implementing "what tree, how linked, where archive" | foundation |
| RM-107 | `knowledge-hygiene` skill — staleness + coverage + broken-link + archive audit over a target root; report + reversible `--fix`. `--gaps` mode adds documentation-coverage detection: nodes missing a known field *and* recurring entities that appear across journals/sources but never got their own node ("what do I talk about and never documented?"). Subsumes the staleness/orphan/link concern that `plan-backlog-hygiene` + `audit-config` cover partially (spec decides fold-as-target vs keep-specialized — no third silo). Solves: bases decay silently; stale state read as current is worse than none, and undocumented topics stay invisible | maintenance |
| RM-108 | `knowledge-synthesize` skill — surface connections that cross nodes of a root (shared blocker, doc contradicting an ADR, forgotten-but-relevant note); seeds/repairs the link convention where missing. Strongest targets: auto-memory (`[[ ]]`, built to be linked) and `docs/` (specs vs ADRs). Solves: every root is a silo; cross-node patterns only surface if you already suspect them | cross-node traversal |
| RM-109 | `knowledge-briefing` skill — generated summary over a target root on a cadence; `--daily` (attention deltas), `--weekly` (rollup). Read-only, grounded; cadence hosted by `/schedule`/`/loop`. Strongest targets: consigliere workspace, `docs/`+roadmap. Solves: a base only speaks when spoken to — nothing surfaces "what changed / what needs you today" | proactive output |
| RM-110 | consigliere lens profile — register the private workspace as a root (fan-out links, archive, threshold) + attach the consigliere lens (political-risk surfacing, per-node `playbook.md`, "thinks like you" voice) so RM-107…109 output reads like the consigliere when target = workspace; honors ADR-007 write-guard. Solves: delivers the manager proactive/synthesis/maintenance layer by reusing the engines, not duplicating them | consigliere |

_RM-106 has a [spec](specs/knowledge-root-registry.md). Architecture decisions settled: config scoping per-repo/per-user with a load-time guard ([ADR-009](adr/009-knowledge-root-config-scoping.md)); hygiene boundary — fold `plan-backlog-hygiene`, keep `audit-config` separate ([ADR-010](adr/010-knowledge-hygiene-boundary.md))._

---

### Cluster 20 — Completion-verification guardrail

_Proposed (added 2026-05-31). Closes the two failure modes the RM-088 PRD ([docs/specs/local-guardrails-quality-style-grounding.md](specs/local-guardrails-quality-style-grounding.md)) explicitly deferred. RM-088 shipped the **syntactic block** (`guardrails` bundle) and the **semantic signal** (`audit-grounding` skill + `grounding-check` Stop hook); the third side of the local-guardrail triad — the **verification signal** — was left out of scope: "non-existent APIs / missing files" and the "claimed done without running" failure mode. An agent can assert a task is complete or passing without ever executing the build/test/typecheck, and reference a symbol the type-checker would reject — neither is caught today (the type-checker only catches it if it is run)._

| RM | Item | Theme |
|----|------|-------|
| RM-111 | `audit-verification` skill + `verification-check` Stop hook — signal-only, mirroring `audit-grounding`'s shape. At task end on a code diff, the hook queues a review; the skill confronts the session's completion claim against run evidence (did the build/test/typecheck actually run this session?) and flags unresolved-symbol / missing-file references the type-checker would reject. Never blocks (the syntactic gate already blocks at commit; this signals the "claimed done without running" gap). Registers in `quality` beside `audit-grounding`; pairs with the `guardrails` syntactic block | local guardrail |

_Seed: the [RM-088 PRD](specs/local-guardrails-quality-style-grounding.md)'s Out-of-Scope section._

_**Status: Cluster 20 complete** — RM-111 shipped in #134. The local-guardrail triad is closed: syntactic **block** (`guardrails`) + semantic **signal** (`audit-grounding`) + verification **signal** (`audit-verification`). The recurring hook is zero-LLM; the judgment is cheap-tier on demand via `/octopus:review-proposals`._

---

### Cluster 21 — Semantic quality/style signal

_**Implemented** (added 2026-06-02). Seeds from [research](research/2026-06-02-audit-style-rules-aware.md): the RM-088 PRD was titled "Quality, Style **& Grounding**" but shipped only the syntactic block (`guardrails`) and the semantic **grounding** signal (`audit-grounding`). The semantic **design/quality** signal — judging conformance to the opinionated rules in `rules/common/*` and flagging over-engineering — was never built. The native `/simplify` cannot fill it (no project rules, no memory across runs, and it may itself introduce the over-abstraction the rules forbid). The fix is the `audit-grounding` shape pointed at a different source of truth: the house rules._

| RM | Item | Theme |
|----|------|-------|
| RM-112 | `audit-style` skill — semantic, signal-only reviewer confronting the diff against the opinionated design rules (`exceptions.md` gate G1/G2/G3, Result-vs-throw, boolean-param→options, magic numbers, guard clauses, layer separation) + active stack rules, with an explicit **anti-over-engineering** dimension (premature abstraction, speculative hierarchy, DRY-before-three). Mirrors `audit-grounding` (signal-only, `warn`/`info`, structural tests); registers in `quality`, orchestrated by `codereview`/`pr-review`/`implement`; **no new Stop hook**. Recurring findings reuse the existing `continuous-learning`/`review-proposals` loop (RM-093 at team level) → rule/CLAUDE.md candidates | local guardrail |

_Decisions: positioned as an `audit-*` sibling (not a `simplify` wrapper); skill-only (no per-session hook, and **not** part of `audit-all`'s domain dispatch — like `audit-grounding`/`audit-verification`, it runs via the review flows); knowledge loop reused, not a new RM. Distinct from `refactor-deepen` (deepens design) and native `/simplify` (generic taste, applies fixes). Implemented: `skills/audit-style/SKILL.md`, `quality` bundle, EN+pt-br docs pages, `tests/test_audit_style.sh`._

---

### Cluster 22 — CLI surface hygiene

_Proposed (added 2026-06-02). Seeds from [research](research/2026-06-02-cli-surface-hygiene.md): a question — "the CLI accepts params not in the help; which, and why?" — surfaced a structural gap, not a docs gap. `cli/octopus.sh` infers commands from file existence (`source cli/lib/<cmd>.sh`, no allowlist), so every lib is an accepted command — including helper libs that silently no-op — and the help is split across two hand-maintained, drifting layers (`bin/octopus` shows 5 commands; the 17 workflow commands appear only on bare `octopus`). Conventional affordances are missing (`octopus --version` prints "Unknown command"; no per-command `--help`), and `doctor` is anemic. The keystone is a declarative command registry that both guards the dispatch and generates the help; the rest builds on it. Build order: RM-113 → RM-114/115; RM-116 is independent._

| RM | Item | Theme |
|----|------|-------|
| RM-113 | Command registry + generated help + lib guard — replace "command = a `cli/lib/*.sh` exists" with a declarative registry (central list or `# @command:` marker); dispatch validates against it (helper libs error instead of no-op); help is **generated** from it and **unified** (`octopus help`/`--help` lists every command, ending the two-layer `bin/octopus` vs `cli/octopus.sh` split). Single source of truth for dispatch guard + help; kills the drift at the source | foundation |
| RM-114 | Conventional CLI affordances — `octopus version`/`--version` (today errors "Unknown command"), `octopus help <cmd>` + `--help`/`-h` per subcommand, `octopus list` (generated), `octopus completions [bash\|zsh\|fish]`. Enabled by RM-113's registry; `version` trivial, `completions` heaviest/lowest | conventions |
| RM-115 | Document the hidden-but-real surface — a "Configuration / Environment" section for the `OCTOPUS_*` env vars, the full `setup` flag set (`--no-hooks`/`--no-workflow`/`--bundle`/`--stack`/`--reviewers`), and the `release` subcommands; bilingual docs-site pages. Mostly docs; part auto-covered by RM-113's generated help | docs |
| RM-116 | `octopus doctor` as the health command — grow it from version/path into read-only detection: stale hook paths in `settings.json` (version-pinned `cache/vX.Y.Z` entries pointing at a deleted release — the class fixed in `deliver_hooks`), rotten cache symlinks, version drift across repos, stale translations. Reuses `audit-config`. Independent of the registry | health |

_Decisions: the `bin/octopus` shim vs `cli/octopus.sh` workflow split is intentional (bootstrap/version-management vs workflow) — RM-113 unifies the **help**, not the binaries. Registry is opt-in (explicit), not opt-out, so the "file = command" coupling that caused the problem is removed. Implementation libs (`knowledge-*`, `consigliere-lens`, `audit-map`, `ui`, `setup-picker`) stay internal — the registry simply omits them._

_**Cluster 22 implemented** (RM-113…116):_
- _**RM-113** — `cli/lib/commands.default` (pipe-delimited registry mirroring `knowledge-roots.default`); `cli/octopus.sh` generates its help from it and rejects any unregistered name (helper libs no longer no-op); `bin/octopus` `print_help` reads the registry so `octopus help` lists global + workflow commands; `help` is first-class. Tests: `tests/test_cli_registry.sh`. Released v1.76.0._
- _**RM-114** — `octopus version`/`--version`, `list`, `help <cmd>` (registry summary), `completions [bash\|zsh\|fish]`. `<cmd> --help` defers to the command's own handler. Tests: `tests/test_cli_affordances.sh`._
- _**RM-115** — `docs/site/reference/cli.mdx` (EN+pt-br): global/workflow commands, full `setup` flags, `release` subcommands, `OCTOPUS_*` env vars; new Reference > CLI Reference sidebar entry._
- _**RM-116** — `octopus doctor` health checks: stale hook paths in `settings.json`, broken cache symlinks, version drift (best-effort). Read-only, never hard-fails on findings. Tests: `tests/test_doctor.sh`. (The setup-side self-heal lives on branch `fix/stale-hook-settings-paths`.)_

---

### Cluster 23 — Token-cost optimization (max usage efficiency)

_**✅ Implemented** — shipped fleet-wide in **#172** (2026-06; RM-117–137), with RM-130's audit `model:` tiers + the opus alias bump completed in **#203**. Measured cut: always-loaded **8,407 → 2,905 tok (−65%)**, total/session **~16,800 → ~9,398 (−45%)**, core↔rules dup **3 → 0**; locked against regression by `scripts/context-budget.sh` + `tests/test_context_budget.sh`. Originally proposed 2026-06-03. Seeds from [research](research/2026-06-03-token-cost-optimization.md): a measured pass over the always-loaded surface and the fan-out orchestrators. The baseline is **~8.4k tokens/session/repo** (`.claude/CLAUDE.md` ~14.5 KB + `rules/common/*` ~19.2 KB) with **confirmed duplication** — `core/guidelines.md` (inlined into the generated CLAUDE.md as `{{CORE}}`) repeats Principles/Security/Testing already expanded in `rules/common/*`. At ~30 sessions/day × 6 repos that is ~7.5M tokens/month of cold re-injection. Governing fact: `.claude/CLAUDE.md` is **generated** by `setup.sh::generate_from_template()` from the `agents/claude/CLAUDE.md` template + `core/*.md`, so every fix edits the **source** and regenerates, never the generated file. Decision: **aggressive** (full progressive disclosure + lang-split + model tiering), shipped as the **baseline default for all repos**. Deepens Clusters 1 (RM-022) & 2 (RM-025/026), which closed individual wins. Build order: RM-131 (measurement) first → Item-1 baseline (RM-117→121) → orchestrators (RM-122→126) → registry/tiering (RM-127→130)._

| RM | Item | Theme |
|----|------|-------|
| RM-117 | Dedup `core/guidelines.md` ↔ `rules/common/{coding-style,security,testing}.md` — rewrite `{{CORE}}` to **reference** the canonical/expanded rules instead of repeating Principles/KISS/DRY/Anti-Patterns/Security/Testing; regenerate via `setup.sh`. ~1.5k tok/session, zero coverage loss | baseline |
| RM-118 | Move `rules/common/exceptions.md` (9.3 KB / ~2.3k tok) to on-demand — the G1–G4 gate + C#/Py/TS examples only matter when introducing `class XException`/`raise`/`throw new`; attach to `audit-style` (RM-112) skill/`REFERENCE.md`, trigger on those patterns, drop from baseline symlink | baseline |
| RM-119 | Thin CLAUDE.md — stop inlining reference material (`commit-conventions`, `pr-workflow`, `task-management`, `architecture`) in `{{CORE}}`; load on-demand from the commands that use them (`commit`, `pr-open`, `triage-issues`, `doc-adr`). Adjust `generate_from_template()` (`CORE_FILES`) + template. Target generated CLAUDE.md ~14.5 KB → ~3–4 KB | baseline |
| RM-120 | Lang-split rules — load `rules/<stack>/**` + minimal `common` per repo via stack profile in `.octopus.yml`/bundles + `setup.sh::deliver_rules`; reuse existing `rules/{csharp,python,typescript}/` and the package-manager detection in `load-context.sh`. Mono-stack repos stop loading other languages' guidance | baseline |
| RM-121 | Compress remaining `rules/common` — deterministic `compress-skill` pass + `context-budget` over the post-dedup files; ~15–25% off the residual block, meaning preserved | baseline |
| RM-122 | Subset-route the review fan-out — `codereview`/`pr-review` send each audit/role only its domain-matching file subset (mirror `audit-all` + `skills/_shared/audit-output-format.md`) instead of the full diff to all 6 agents. ~40–60% of diff tokens | orchestrators |
| RM-123 | Gate dispatch on the zero-LLM audit map — feed `cli/lib/audit-map.sh` (already used by `pre-push-audit-suggest`) into `codereview`/`pr-review` to dispatch only matched audits; `architect` conditional on size/risk, not always-on | orchestrators |
| RM-124 | Single-pass review for small PRs (< ~150 lines) — one consolidated reviewer, diff read once, instead of fan-out | orchestrators |
| RM-125 | `audit-all` default = triggers-matched audits (not the fixed 4) + memoize by SHA to skip re-audit of an unchanged ref (reuse `skills/_shared/audit-cache.md`) | orchestrators |
| RM-126 | `dev-flow` — make expensive steps opt-in (Step 3 self-review, Step 6 release); run self-review only pre-merge, not every iteration | orchestrators |
| RM-127 | Bundle-per-stack delivery — deliver only the skills/roles the repo's stack needs (backend repo doesn't list frontend/vercel/launch-*); reuse `bundles/` + `expand_bundles`/`deliver_skills`. Trims the ~117-item session registry to what's reachable | registry |
| RM-128 | Trim `description:` frontmatter across ~117 skills/commands to one dense line (it's the text the session registry lists) | registry |
| RM-129 | Consolidate families (`audit-*`/`doc-*`/`knowledge-*` sub-modes) + remove skill↔command redundancy (items duplicated in both `skills/` and `commands/`) | registry |
| RM-130 | ✅ **Implemented** (dispatch wording #172; audit `model:` tiers #203) — each `audit-*` skill declares a `model:` tier (domain audits → `sonnet`, signal/config → `haiku`; never Opus), honored by `skill_matcher.py` and by the `codereview`/`pr-review` dispatch (spawns each audit as a sub-agent on its declared tier); adjudicating roles (`architect`/`dba`/`security`) stay Opus. Biggest **$** multiplier on the 6-agent fan-out. Tests: `tests/test_model_tiering.sh` | cross-cutting |
| RM-131 | Measurement harness + CI budget check — extend `context-budget` to report tokens (CLAUDE.md, each `rules/**`, registry-description sum, total) + `tests/test_context_budget.sh` failing over a ceiling (CLAUDE.md > 4 KB; any core↔rules dup). **Build first**: provides before/after for every RM and stops silent regrowth | cross-cutting |

_Decisions: edit source + regenerate (never the generated `.claude/CLAUDE.md`); baseline-for-all (not opt-in) with safety via the RM-131 budget check + cross-stack verification (C#/Python/TS); Stop hooks excluded (zero-LLM, deferred cost). Reuses existing machinery — `context-budget`, `compress-skill`, `skills/_shared/*`, `cli/lib/audit-map.sh`, `rules/{csharp,python,typescript}/` — rather than new abstractions._

_**Cluster 23 complete** on `perf/token-cost-optimization` (added 2026-06-03). All 15 RMs (RM-117…131) landed. Measured per-session cut (corrected counter): **always-loaded 8407 → 2905 tok (−65%)**, **registry 8013 → 6137 tok (−23%)**, **total ~16420 → ~9042 tok (−45%)**, `core↔rules` dup 3 → 0. The `test_context_budget` ratchet enforces it; touched tests green (5 unrelated failures pre-exist on `main`: `test_workflow_commands`, `test_concatenate_agent`, `test_respond_to_review`, and the `mktemp`-env flakes `test_commands`/`test_hooks_injection`)._

_Key finding: the **registry listing** (every skill/command `description:`, loaded each session) was the biggest single cost — 8013 tok — and the first-line budget counter was blind to multi-line `description: >` blocks (RM-128 fixed the counter, then trimmed 42 descriptions). The always-loaded baseline work (RM-117/118/119/121) is the larger structural win._

- _**RM-131** — `scripts/context-budget.sh` (source-based) + `tests/test_context_budget.sh` ratchet._
- _**RM-117** — `core/guidelines.md` → pointer; principles/security/testing load once via `rules/common`. 8407 → 7989._
- _**RM-119** — `core` symlink delivery (`.claude/core/`) for template agents; only the pointer stays inline. CLAUDE.md 3199 → 628; 7989 → 5418._
- _**RM-118** — `exceptions.md` on-demand (`ON_DEMAND_RULES`). 5418 → 3089._
- _**RM-121** — compress `rules/common` prose (patterns/security/testing). 3089 → 2905._
- _**RM-122/123/124** — `codereview`/`pr-review`: subset-route per domain, gate dispatch on `audit-map`, single-pass small PRs._
- _**RM-125/126** — `audit-all` skips empty-subset audits; `dev-flow` self-review opt-in/pre-merge._
- _**RM-130** — `audit-*` tiered to the cheapest model; roles keep Opus._
- _**RM-120/127** — lang-split + bundle-per-stack guarantees locked by `test_lang_split.sh` (mechanism pre-existed; coupling rules into intent bundles rejected as a design regression)._
- _**RM-128** — registry counter fixed + 42 descriptions trimmed to activation hints (24 verbose + 18 mid-size). 8013 → 6137._
- _**RM-129** — `test_command_delegation.sh` locks the skill↔command delegation pattern (no always-loaded token to reclaim; bodies are on-demand)._

_Follow-up vectors (RM-132…135, same branch — found by auditing what Cluster 23 didn't touch):_
- _**RM-134** — harness now counts **role descriptions** (listed as agents every session, +~398 tok, previously invisible) and **per-stack rule budgets** (csharp/python/typescript), with ratchets._
- _**RM-133** — trimmed the 4 verbose role descriptions (consigliere/mentor/dba/security). registry 6535 → 6493._
- _**RM-132** — stack rules turned out **example-heavy** (code is the value) with terse prose; only safe automated cut was the csharp override boilerplate (3463 → 3353). python/typescript left intact rather than gut examples._
- _**RM-135** — guard for SKILL.md bodies over the 250-line guideline (on-demand cost); `respond-to-review` compressed 313→213 (also fixed a pre-existing `Batching` test gap), oversized 4→3. The other 3 (dotnet/delegate/launch-release) are example/template-heavy — left and locked._
- _**RM-136** — narrowed over-broad `triggers:` (consumed by setup for the concatenate-agent stub decision): dropped `paths: ["**/*"]` on audit-grounding/style/verification and common-word keywords (token/sql/org/workspace/price/checkout/pattern/knowledge/plan) so concatenate agents stub them in repos that don't use them. No effect on Claude Code (description-driven)._
- _**RM-137** — `implement` trivial-change fast path: a typo/rename/config bump (no testable behavior, nothing in data/auth/money/tenant/contract) skips the full five-practice loop. Cuts routine overhead on the highest-frequency auto-activated skill, the real per-task cost on Claude Code._

---

### Cluster 24 — Stack-aware, granular setup

_Proposed (added 2026-06-04). Seeds from [research](research/2026-06-04-stack-aware-setup.md): `octopus setup` installs coarsely and never detects the stack. `.octopus.yml` only gets `rules:` via the hardcoded `--stack` flag (no repo scan, no picker stack selection); intent bundles (`backend`/`fullstack`) pull all four `dba-*` regardless of DB; `starter`/`quality` ship situational skills atomically. `fleet-bootstrap` already auto-detects stack profiles (`*.csproj`→dotnet, `package.json`→node, `pyproject.toml`→python) for the multi-repo flow, and the `dba-*` skills carry DB signals in their `triggers.keywords` — the fix brings that detection down into single-repo setup and splits the axes (intent bundle vs stack/db profile). Decisions: detect + confirm in picker; stack/db profiles as a new axis; rebalance defaults (affirmed-DB only, split `quality`, trim `starter`). Build order: detection (RM-138/139) → profiles axis (RM-140/141) → rebalance (RM-142/143) → exclude + tests (RM-144/145)._

| RM | Item | Theme |
|----|------|-------|
| RM-138 | Single-repo stack/DB auto-detection — `_detect_stack()` in `cli/lib/setup.sh` reusing fleet detect signals (`*.csproj`→csharp, `package.json`+framework→typescript, `pyproject.toml`→python) + DB signals from the `dba-*` `triggers.keywords`. Read-only; emits detected stacks+DBs | detection |
| RM-139 | Picker confirmation + manifest population — a **Stack/Database** picker section with detected items pre-checked (`PICKER_STACK`/`PICKER_DBS`); `_setup_generate_manifest` writes resolved `rules:`+`profiles:`, replacing the hardcoded `--stack` case | detection |
| RM-140 | Stack/DB profiles as a setup axis — bundles with `category:` (reuse `expand_bundles`): `stack-csharp` (dotnet + csharp rules), `stack-typescript`, `stack-python`; `db-mssql`…`db-redis` (each its `dba-*`); picker groups by category | profiles |
| RM-141 | Intent bundles go stack-agnostic — remove the 4 `dba-*` from `backend`/`fullstack` (from `db-*` profiles now); remove `dotnet` from the `--stack` hardcode (from `stack-csharp`) | profiles |
| RM-142 | Split the `quality` bundle — `quality-audits` (blocking), `quality-signals` (signal-only + audit-config + refactor-deepen), `knowledge-ops` (knowledge-*); move `fleet-*` to `tech-lead`/`fleet`. `quality` may stay a composer for compat | rebalance |
| RM-143 | Trim `starter` defaults — move `map-system` (manual-only) and `delegate` (situational, 305L) into an opt-in `workflow-extras` bundle; `starter` keeps the core loop | rebalance |
| RM-144 | Manifest `exclude:` — drop listed members from the resolved set after `expand_bundles` (e.g. `exclude: [dba-mongodb]`); picker member-deselect is a stretch | granularity |
| RM-145 | Detection/profile tests + per-profile budget — `test_stack_detection.sh`, update `test_bundles.sh` (no `dba-*` in backend/fullstack), extend `context-budget`/ratchet with a per-bundle/profile budget | verification |

_Decisions: profiles modeled as `category:`-tagged bundles to reuse `expand_bundles` (no new resolver); detection confirmed in the picker, not auto-applied; `quality` kept as a composer of the new sub-bundles to avoid breaking repos that list only `quality`. **Migration:** removing `dba-*` from `backend`/`fullstack` and splitting `quality` is breaking for repos that list those bundles and don't re-run setup — detection re-adds the right `db-*`/stack profiles on the next `octopus setup`/`update`, and `fleet-bootstrap` recomposes the fleet. Edits the source (`cli/lib/setup.sh`, `setup.sh`, `bundles/`, `setup-picker.sh`), never the generated `.octopus.yml`/`.claude/`._

_**Cluster 24 complete** on `feat/stack-aware-setup`. All 8 RMs landed; suite green (86/86 bash + pytest). A C#+MSSQL repo's `octopus setup` now writes `bundles: [starter, …, stack-csharp, db-mssql]` and carries no foreign language/DB._
- _**RM-140** — 7 profile bundles (`stack-csharp/typescript/python`, `db-mssql/postgres/mongodb/redis`); resolve granularly via `expand_bundles`, no new resolver._
- _**RM-138** — `_detect_stack()` in `cli/lib/setup.sh`: stack from file presence, DB from driver signals. Self-contained, tested (`test_stack_detection.sh`)._
- _**RM-139** — detection wired live: `--stack` maps to profiles, auto-detection appends them, picker pre-checks them; `_setup_generate_manifest` writes profiles into `bundles:` (dropped the hardcoded skills:/rules: case)._
- _**RM-141** — `backend`/`fullstack` stack-agnostic: the 4 `dba-*` removed (come from `db-*` profiles); dba reviewer role kept._
- _**RM-142** — split `quality` into `quality-audits`/`quality-signals`/`knowledge-ops` (additive; `quality` stays the full composer)._
- _**RM-143** — trimmed `starter` (9 skills); `map-system` + `delegate` moved to a new opt-in `workflow-extras` bundle._
- _**RM-144** — manifest `exclude:` subtracts a member post-expansion (`_apply_excludes`)._
- _**RM-145** — end-to-end focused-stack guarantee test locks the granularity win._
- _**RM-146** — picker member-deselect (the RM-144 stretch): an opt-in `customize` step lists the skills/roles of the chosen bundles, all pre-checked; whatever you uncheck is written as the manifest `exclude:` and dropped by `_apply_excludes`. Tested via `test_member_deselect.sh` (member union + exclude write + end-to-end drop)._

---

### Cluster 25 — Code-quality metrics / health tracking

_Proposed (added 2026-06-04). Seeds from [interview](specs/2026-06-04-quality-metrics.md): track the health of deterministic code-quality metrics (coverage, cyclomatic complexity, module size, dependency structure) over time and per-PR, motivated by the rising share of harness-authored code but measured identically for every PR. The author gets a **local, non-blocking** read at PR-open with a **dual delta** (vs. last-main baseline = trend; vs. local `main` HEAD = this-PR impact). Numbers are always cheap (tooling, ≈0 tokens); a low-cost model is invoked **only** on a threshold breach. History lives on a dedicated **orphan ref** (`octopus/quality-metrics`), written by a single Action reacting to `push:main` — fresh per-merge, conflict-free (reader/writer split + squash-merge serialization), and never pushing to the protected `main`/`release/*`. Thresholds are **ratchet-by-default + optional absolute** (cf. `.octopus.yml` precedence, ADR-005/RM-069). Adapters are **pluggable via the existing stack detection** (Cluster 24); v1 ships **C#** and **TypeScript**. Packaged as a new `quality-metrics` bundle (measurement axis, sibling to `quality-audits`/`quality-signals`); adapters ship inside `stack-csharp`/`stack-typescript`. Mutation testing, AI/agent attribution, the cross-repo manager dashboard, and a blocking gate are explicitly **out of v1**._

| RM | Item | Theme |
|----|------|-------|
| RM-147 | `quality-metrics` — local PR-time dual-delta read of coverage/complexity/module-size/deps over a per-merge orphan-ref baseline; ratchet+absolute thresholds; LLM curation only on breach; C#/TS adapters; new `quality-metrics` bundle + writer-Action template | completed → #175 |

_Status: **completed (#175, 2026-06-04)**. Spec: [2026-06-04-quality-metrics.md](specs/2026-06-04-quality-metrics.md). Open questions resolved during implementation: tool pinning (`lizard` for complexity+size; `coverlet`→Cobertura and `vitest`→LCOV for coverage; `madge` for TS cycles; `dotnet list reference`+Tarjan for C# cycles, thinner than TS); baseline shape = single `baseline.json` snapshot; an absolute target is authoritative when satisfied (no ratchet on top); low-cost model `claude-haiku-4-5`, overridable via `OCTOPUS_LOW_COST_MODEL`._

_**Cluster 25 complete.** RM-147 landed via #175; suite green (`test_quality_metrics` 60/0 incl. injection guards, pytest 106, context-budget under ratchet, site build green). v1 caveats: adapter integration tests are structural (real tooling not installed locally), `vs_main` is a baseline-proxy approximation, and a security review of the merge closed an awk code-injection from untrusted config/baseline values._

---

### Cluster 26 — code-metrics catalog expansion

_Proposed (added 2026-06-06). Seeds from [research](research/2026-06-06-code-metrics-expansion.md): the v1 (RM-147) shipped four deterministic metrics; an interview scoped the next wave against three pains — code decay (B1), unaddressed readability/best-practices (B2), and unassessed load risk in high-traffic apps (B3). The governing decision was **deterministic over non-deterministic on every branch**: an LLM-scored readability grade and a real load test were both discarded as breaking the "deterministic, ≈0-cost-in-the-common-case, signal-never-gate, dual-delta" contract. Split by effort/risk (leverage-by-effort): the cheap-and-reliable pack ships as v2; the two capabilities needing new infra or risky heuristics are v3. New metric fields land as extra keys in the `octopus/code-metrics` orphan-ref `baseline.json`, enabling cross-repo aggregation at the storage level — exercising it (a manager dashboard) stays out of scope. Build order: RM-148 (v2) → RM-149 / RM-150 (v3, independent)._

| RM | Item | Theme |
|----|------|-------|
| RM-148 | v2 metric pack — debt markers + readability counters + doc coverage | v2 / leverage |
| RM-149 | v3 hotspots — churn × complexity (new git-history capability) | v3 / decay |
| RM-150 | v3 perf-proxy — static performance-risk heuristic for high-traffic paths | v3 / load risk |
| RM-151 | `perf_risk` — detect loops with the brace on the next line (Allman) | follow-up / fix |
| RM-152 | Publish the release public signing key for turnkey GPG verify in CI | follow-up / security |
| RM-153 | Setup stamps the writer-Action's `OCTOPUS_REF` at delivery (kill the hardcoded version) | follow-up / delivery |
| RM-154 | Release signing key rotated (old key retired, unrevocable — passphrase lost) | follow-up / security |
| RM-155 | `install.sh` verifies checksum + signature on the default GitHub path | follow-up / security |

_**Cluster 26 implemented** on `feat/code-metrics-expansion` (#191, pending merge). All three RMs landed as 11 new metrics (9 v2 + hotspots + perf_risk) on both stacks. Key decisions resolved in build: the hardcoded dispatch `case` became a data-driven registry (`cm_metric_spec`: direction|block|field); all new metrics are deterministic shell heuristics (grep/awk/lizard/git), ratchet-only by default; `perf_risk` is `info`-only (never gated); dead-code counts only *marked* dead code; the writer-Action now produces `baseline.json` via `octopus code-metrics --emit-baseline` (shared adapters, zero YAML re-implementation) and runs with `fetch-depth: 0` for the hotspots churn window. Suite: `test_code_metrics` 95/0 (Sections 10–15 added)._

### RM-148 — v2 metric pack: debt markers + readability counters + doc coverage

- **Priority:** 🔴 High
- **Effort:** medium
- **Status:** implemented
- **Added:** 2026-06-06
- **Research:** [code-metrics-expansion](research/2026-06-06-code-metrics-expansion.md)

Add the cheap, low-false-positive deterministic pack to `code-metrics`, covering
B2 (readability) in full and B1 (decay) in part:

- **Debt markers** — counts of `TODO`/`FIXME`, `@deprecated`, *marked* dead code,
  and `eslint-disable`/`#pragma warning disable`.
- **Readability counters** — nesting depth, parameter count, magic numbers, lint
  finding density (`lizard` already covers part; define per-stack adapters for
  the rest).
- **Doc coverage.**

All plug into the existing dual-delta, `.octopus.yml` per-layer config, orphan-ref
baseline, and LLM-on-breach curation. Stacks: C#+TS.

**Open questions for the spec:** ratchet-only vs. optional-absolute per metric
(a legacy repo with 5,000 TODOs must not be born "red"); dead-code counts
*marked* only in v2 (reachability deferred); tooling beyond `lizard` for
magic-numbers and doc-coverage.

**Rationale:** Highest leverage per unit of effort — covers B2 entirely and part
of B1 with near-zero false positives and no new infrastructure. Objective
counters the team cannot contest, which is the point of the B2 pain.

---

### RM-149 — v3 hotspots: churn × complexity

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** implemented
- **Added:** 2026-06-06
- **Research:** [code-metrics-expansion](research/2026-06-06-code-metrics-expansion.md)

Surface the files that change often *and* are complex (churn × complexity) to
pinpoint where decay risk concentrates — the remainder of B1. Requires a **new
capability**: reading git history (today's metrics are snapshot/diff only).

**Rationale:** High reading value and low false-positive, but gated behind new
git-history infrastructure, so it is split out of the v2 pack rather than blocking it.

---

### RM-150 — v3 perf-proxy: static risk heuristic for high-traffic paths

- **Priority:** 🟡 Medium
- **Effort:** high
- **Status:** implemented
- **Added:** 2026-06-06
- **Research:** [code-metrics-expansion](research/2026-06-06-code-metrics-expansion.md)

Address B3 (load risk) *within the contract* — a static PR-time proxy of
performance risk (hot path touched, query-in-loop, new O(n²), allocation on a hot
path), **not** a real load test. Per-language AST heuristic.

**Rationale:** The only B3 survivor (real load testing was discarded as
out-of-contract). Highest effort and **high false-positive risk** of the three,
so deliberately sequenced last.

---

### RM-151 — `perf_risk`: detect Allman-brace loops

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-06-06
- **Research:** [code-metrics-expansion](research/2026-06-06-code-metrics-expansion.md)

`cm_perf_scan` only opens a loop's scope when the loop keyword and its `{` share
a line. In Allman-brace codebases — idiomatic C#, where `{` sits on its own line
— no loop is ever "active", so `perf_risk` reads **0** regardless of real
query/alloc-in-loop or nested loops. Found while configuring a real C# repo
(`tatame`): `perf_risk` was 0 across the whole api.

Fix: track a *pending loop* across the opener line and the next `{` (look-ahead),
so an Allman `foreach (...) \n {` registers the loop scope. Keep it info-only.
Add a C# Allman fixture to `test_code_metrics.sh`.

**Rationale:** Without this, `perf_risk` is dead weight for the entire .NET
fleet — the stack the metric most needs to serve (high-traffic APIs).

---

### RM-152 — publish the release public signing key (turnkey CI GPG verify)

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented
- **Added:** 2026-06-06

_**Implemented.** The signing key was published to **keys.openpgp.org**
(out-of-band, per the spec — not committed to the repo) with the email verified
so the UID is served. Fingerprint `A146CD8A4E3B132E7653DBF65BD2508E6319D976`. The
writer-Action now fetches the key by full fingerprint (`gpg --recv-keys`),
downloads the signed release tarball, runs `gpg --verify` **fail-closed**, and
runs `cli/octopus.sh` from the verified tree — no `curl install.sh | bash` of an
unverified script. Verified end-to-end against v1.84.1 ("Good signature"). The
fingerprint is pinned in the consumer's workflow (the anchor a compromise of
Octopus can't reach)._

The `code-metrics-writer` template installs the CLI via the official installer
pinned to a release tag; the installer always verifies the tarball SHA-256, but
**GPG signature verification (maintainer authenticity) needs the public key in
the runner's keyring** — and the project does not publish that key anywhere
convenient today (the private key is a GH Actions secret; only the signing
*pipeline* exists, RM-009/RM-020). So CI currently runs with
`OCTOPUS_SKIP_SIGNATURE=1` (checksum-only), which defends against a corrupted
download but not a repo/release compromise.

Fix: publish the release **public** key (commit `octopus-release.pub` to the
repo *and* attach it as a release asset), document
`OCTOPUS_GPG_IMPORT_KEY`/`OCTOPUS_GPG_KEYRING`, and flip the writer template to
import it + drop the skip. Surfaced configuring `tatame`'s writer: the
pinned-installer switch is checksum-safe, but signature verification is the
piece that closes the supply-chain gap the security review flagged.

**Rationale:** Turns the installer's advertised signing into a guarantee
consumers can actually use — the difference between "the download wasn't
corrupted" and "the maintainer signed this".

---

### RM-153 — setup stamps the writer-Action's pin at delivery

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-06-06

`code-metrics-writer.yml` hardcodes `OCTOPUS_REF` to a specific commit SHA. Two
problems with hardcoding a version in a **distributed** template:

- **Self-reference**: the template lives inside the repo it pins, so it can't
  point at its own release (committing the SHA changes the SHA). It shipped in
  v1.84.0 pinned to v1.83.0's SHA — and v1.83.0 had no `--emit-baseline`, so the
  shipped writer was broken until manually bumped.
- **Staleness**: every consumer repo is frozen at whatever SHA the template
  carried, bumped only by hand, repo by repo.

Fix: the **source** template carries a placeholder (e.g. `{{OCTOPUS_SHA}}`);
`setup.sh`/`deliver_*` substitutes the SHA of the Octopus version *that repo is
installed at* when it writes the file into the consumer repo, and `octopus
update` re-stamps it. Each repo's writer then matches its own installed Octopus,
with no self-reference and no manual drift. Pairs with RM-152 — once the public
key is published, the stamped value can become a release tag with GPG verify
instead of a bare SHA.

**Rationale:** Removes the hardcoded-version smell at the root: a pinned
integrity anchor that is *correct per repo* and maintained by the tooling, not
by hand-editing a fleet of workflow files.

---

### RM-154 — release signing key rotated (old key retired, unrevocable)

- **Priority:** 🟢 Low
- **Effort:** trivial (record)
- **Status:** done
- **Added:** 2026-06-07

The original release signing key (`A146CD8A4E3B132E7653DBF65BD2508E6319D976`,
created 2026-04-19) had its passphrase lost — it existed only in the
`OCTOPUS_RELEASE_GPG_PASSPHRASE` secret (write-only, unrecoverable) and not in a
password manager. CI signing kept working (the secret unlocks it), but the
maintainer can no longer operate it by hand — and crucially **cannot revoke
it** (revocation needs the private key + passphrase).

Rotated 2026-06-07 to a fresh key **`63C35E66917CE4540CD27592C8BA059A0322F3CD`**
(RSA-4096, expires 2028-06-06, clean UID): new keypair generated, both release
secrets updated, public key published to keys.openpgp.org (email-verified), and
the writer-Action pin (`OCTOPUS_FPR`) bumped — shipped in **v1.84.2**, the first
release signed by the new key.

The old key is **retired, not revoked** (passphrase lost). Residual risk is low:
the private key never leaked (it became *inaccessible*, not public), so no one
can sign with it either. Lesson: store the signing passphrase in the password
manager at generation time, not only in the CI secret.

---

### RM-155 — install.sh verifies checksum + signature on the default GitHub path

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** done
- **Added:** 2026-06-07

`resolve_checksum_url`/`resolve_signature_url` in `install.sh` only returned a
URL when `OCTOPUS_INSTALL_ENDPOINT` was set. On the **default** path
(`install.sh --version vX` straight from GitHub) they returned empty, so the
whole verify block was skipped — **SHA-256 and GPG verification were silently
inert, and `OCTOPUS_REQUIRE_SIGNATURE` was a no-op** (it lived inside the
URL-gated block). A consumer running `install.sh --version vX
OCTOPUS_REQUIRE_SIGNATURE=1` got a false sense of safety. Surfaced configuring
`tatame`'s writer, which uses exactly that flow.

Fix: both resolvers fall back to the GitHub release asset URL (mirroring
`resolve_tarball_url`); `OCTOPUS_REQUIRE_SIGNATURE` also fails closed when no
signature URL resolves at all. Verified live against v1.84.2: with the key →
"Signature valid" + install; without the key → fail-closed, no install.
Regression-locked by `tests/test_install_signature.sh`. Ships in v1.84.3.

---

### Cluster 27 — Cross-assistant command parity

_Proposed (added 2026-06-09). Surfaced in use: `/octopus:*` workflow commands (pr-open, pr-review, release, …) show up in Claude Code and OpenCode but not in GitHub Copilot. Root cause is by design — `agents/copilot/manifest.yml` sets `native_commands: false`, so `setup.sh` never materialises `commands/*.md` for Copilot; the only command surface it gets is the text list of user-defined `.octopus.yml` commands appended to `.github/copilot-instructions.md` by `append_commands_section`. Copilot **does** support repo-scoped slash commands as **prompt files** (`.github/prompts/*.prompt.md`) — but only in the IDE clients (VS Code, Visual Studio, JetBrains); the Copilot **CLI** does not ([github/copilot-cli#618](https://github.com/github/copilot-cli/issues/618), closed unimplemented). So parity is achievable for IDE Copilot now, with a text/CLI fallback for the terminal._

| RM | Item | Theme |
|----|------|-------|
| RM-156 | Render Octopus workflow commands as Copilot IDE prompt-files (`.github/prompts/`), with a CLI text fallback | parity / multi-agent |
| RM-157 | `octopus setup` picker offers agent selection (no hand-editing `.octopus.yml`) | setup UX / discoverability |

### RM-156 — Deliver workflow commands to Copilot as prompt-files

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** in progress — [Spec](specs/copilot-command-parity.md), [ADR-011](adr/011-capability-gated-delivery.md)
- **Added:** 2026-06-09

`/octopus:pr-open`, `/octopus:pr-review`, `/octopus:release`, etc. are defined once
in `commands/*.md` and delivered natively only to agents whose manifest declares
`native_commands: true` (Claude → `.claude/commands/`, OpenCode →
`.opencode/commands/`). Copilot's manifest is `native_commands: false`, so those
commands never reach it — the user sees no `/pr-open` in Copilot.

GitHub Copilot **does** support repo-scoped slash commands as *prompt files*
(`.github/prompts/<name>.prompt.md`, invoked as `/<name>` in chat) — but only in the
IDE clients (VS Code, Visual Studio, JetBrains). The Copilot **CLI** has no
equivalent yet (feature request github/copilot-cli#618, closed without
implementation), so a prompt-file does nothing in the terminal.

Proposal:

- Add a `delivery.commands` rendering path for Copilot (new method, e.g.
  `prompt_files`) that emits each `commands/*.md` to
  `.github/prompts/octopus-<name>.prompt.md`: strip the Octopus `name:`/`cli:`
  frontmatter, add the Copilot prompt frontmatter, and translate the argument
  placeholder (`$ARGUMENTS` → `${input}`). Gate it on a capability
  (e.g. `native_prompt_files`), not on the agent name — keep the manifest-driven
  altitude so JetBrains/Visual Studio reuse the same method.
- Keep a **CLI fallback** for terminal Copilot: extend `append_commands_section`
  (or a sibling) so the workflow commands are listed in
  `.github/copilot-instructions.md` as their `octopus <name>` CLI equivalents.

**Open questions for the spec:** exact prompt-file frontmatter mapping (mode/tools);
argument-placeholder translation across agents; whether the same method also serves
JetBrains/Visual Studio; the `octopus-` prefix to avoid collisions with user prompt
files.

**Rationale:** Closes a visible parity gap for the fleet (6+ repos, mixed
assistants) — the same standards-bearing workflows should be one keystroke away
regardless of which assistant a teammate uses. Extends the manifest-driven
multi-agent architecture; cheap for IDE Copilot, honest about the CLI limitation.

### RM-157 — `octopus setup` picker offers agent selection

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** implemented (this PR — `--agents` flag + picker agent screen)
- **Added:** 2026-06-09

The interactive `octopus setup` picker (`cli/lib/setup-picker.sh`) lets the user
choose bundles, individual skills/roles/rules, hooks, workflow commands, reviewers,
and MCP servers — but **not** which AI assistants to configure. The agent list lives
only in the `.octopus.yml` `agents:` key, so enabling a new assistant (e.g. adding
`copilot`) means hand-editing YAML. The available agents are discoverable as
`agents/*/manifest.yml` (today: `claude`, `codex`, `copilot`, `gemini`, `opencode`),
so the picker has everything it needs to offer them.

Surfaced right after RM-156 made Copilot a first-class command target: the feature
exists, but a user would never discover it from `octopus setup` alone.

Proposal:

- Add an **agent multi-select screen** to the picker (fzf path + bash fallback,
  matching the existing two-path structure), enumerating `agents/*/manifest.yml`
  with a one-line description, defaulting to the current `.octopus.yml` `agents:`
  set, and writing the selection back to `.octopus.yml`.
- Show each agent's headline capabilities (e.g. native commands vs. prompt-files vs.
  instructions-only) so the choice is informed.

**Open questions for the spec:** where the screen sits in the flow (before bundles,
since rules/skills/commands are delivered per agent); how it round-trips the
`agents:` block while preserving long-form `output:` overrides; whether to warn when
deselecting an agent that already has generated files on disk.

**Rationale:** Discoverability — the manifest-driven multi-agent architecture is a
headline feature, but it is invisible in the one place a user configures the repo.
Pairs directly with RM-156 (Copilot parity is moot if nobody can turn Copilot on
without reading the YAML).

---

### RM-158 — `install.sh` self-bootstraps the release key by fingerprint

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** implemented (this PR)
- **Added:** 2026-06-09

`octopus update` on a fresh machine failed with `GPG signature verification
failed for octopus.tar.gz`. Root cause: `verify_signature()` ran `gpg --verify
--no-auto-key-locate` and only passed if the release public key was **already**
in the user's keyring. On a clean box the key is absent, gpg reports "No public
key", and the install/update aborts. RM-155 wired the default GitHub path through
verification — which is exactly why the missing key now surfaced as a hard error
instead of being silently skipped.

The writer-Action (RM-152) already solved this in CI by fetching the key by its
**full fingerprint** (`gpg --recv-keys`) — the out-of-band pin, since a keyserver
cannot serve a different key for a given fingerprint. The fix gives the installer
the same self-bootstrap:

- Pin `OCTOPUS_RELEASE_FPR` (`63C3…F3CD`, the rotated v1.84.2+ key, RM-154) and
  fetch it from `OCTOPUS_GPG_KEYSERVER` (default `keys.openpgp.org`) when absent.
- Verify via `--status-fd` and require `VALIDSIG` from the **pinned** primary
  fingerprint — a foreign key already in the user's keyring can no longer satisfy
  verification on the default path.
- **Graceful degradation:** if the key can't be obtained (offline / unreachable
  keyserver), warn and continue on SHA-256 only; `OCTOPUS_REQUIRE_SIGNATURE=1`
  turns that case into a hard failure for strict consumers (CI).
- Override paths (`OCTOPUS_GPG_KEYRING` / `OCTOPUS_GPG_IMPORT_KEY`) keep their
  bring-your-own-trust-root semantics untouched.

**Rationale:** Closes the last gap between "the installer advertises GPG signing"
and "a clean machine actually verifies it" — without asking users to seed a
keyring by hand. The fingerprint stays the trust anchor; the keyserver is just
transport.

---

### RM-159 — Deliver core workflow commands to the Copilot CLI as custom agents

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented (this PR)
- **Added:** 2026-06-09

RM-156 delivers Octopus commands to Copilot as prompt-files
(`.github/prompts/*.prompt.md`), but those are **IDE-only** — the Copilot **CLI**
does not read them (upstream feature requests: github/copilot-cli #618, #1113,
#2829). So an Octopus workflow like `pr-open` was unreachable from the terminal
under Copilot.

The CLI *does* have a native, no-code extension point: **custom agents**
(`.github/agents/*.agent.md`, markdown + YAML frontmatter), invocable via
`copilot --agent=<name>`, `/agent`, or implicit selection. This delivers a
**selected** subset of workflow commands as `.github/agents/octopus-*.agent.md`.

Design decisions:

- **Selective (option B), not 1:1.** Only terminal-driven workflows ship as
  agents — `dev-flow, implement, debug, commit, branch-create, codereview,
  pr-open, pr-review, pr-comments, pr-merge, release`. The doc-/audit-/knowledge-
  families stay IDE-only; converting all ~46 commands would clutter the `/agent`
  picker and bend the "agent = role" semantics.
- **Capability-gated (ADR-011), not field-gated.** Emission is driven by a
  `native_cli_agents` capability flag (symmetric to `native_prompt_files`), so any
  future agent reuses the renderer with one manifest line and `setup.sh` stays
  agent-agnostic.
- **Selection lives in the copilot manifest**, not the command source
  (`delivery.commands.cli_agents_select`). The canonical `commands/*.md` are read
  read-only, so **other agents' delivery (Claude) is provably unaffected** — a
  test asserts no `.github/agents/` is produced for Claude.
- **Additive, not a replacement.** A selected command gets both an IDE prompt-file
  and a CLI agent.
- **Minimal, version-robust frontmatter** (`name` + `description` only). Copilot
  CLI flags `model`/`argument-hint`/`target` as unsupported across releases
  (github/copilot-cli #1195, #2133); the body is the agent's system prompt, and
  `$ARGUMENTS` is translated to prose (no `${input}` token exists in CLI agents).
- **Anti-collision:** the `octopus-` prefix and prune-by-prefix are scoped to
  `*.agent.md`. Copilot does not deliver role agents today; if it ever does, the
  command set and role set must stay name-disjoint (they are now).

**Rationale:** Closes the last leg of Copilot parity — the terminal-driven
workflows (PR loop, dev-flow, release) now run under the Copilot CLI, not just
the IDE, reusing the same single command source.

---

### RM-160 — Tier the cheap-class non-audit skills off Opus (RM-130 phase 2)

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented (this PR)
- **Added:** 2026-06-11

RM-130 tiered the `audit-*` family; the same gap remained across other skills
whose body already says the LLM step is mechanical/narration but that declared no
`model:`, so they ran on the session model (Opus). A catalogue pass classified
each by the work its LLM step actually does:

- **`model: haiku`** — `knowledge-briefing`, `knowledge-synthesize` (both
  explicitly "run on the cheapest tier / `--model haiku`" in their bodies),
  `knowledge-hygiene`, and `code-metrics` ("low-cost Haiku-class model invoked
  only when a metric crosses a threshold"). Deterministic core + thin narration.
- **`model: sonnet`** — `compress-skill`, `map-system`, `launch-release`,
  `scaffold-skill`, `continuous-learning`, `definition-of-done`. Real reasoning
  over content (semantic rewrite, architecture synthesis, re-voicing, the
  manager grill) but not architecture/code-gen — off Opus, conservatively Sonnet.
- **Kept Opus** — `debug`, `implement` (hands-on reasoning + code generation);
  `consigliere-lens` is already `opus` by design (political "thinks like you"
  judgement). **Skipped** the zero-LLM skills (`enforce-precommit`,
  `consigliere-bootstrap`, `context-budget`) — pure bash, no model call to tier.

The tier is honoured by `cli/control/skill_matcher.py` (the daemon / `octopus`
CLI path, where cadence jobs like `knowledge-briefing --daily` actually run) and
documents the intended tier for any orchestrator that dispatches the skill — the
same mechanism RM-130 used. Locked by `tests/test_skill_tiering.sh`.

**Rationale:** The audit fan-out was the burst cost; this is the steady-state
one — the cadence/knowledge/metrics skills no longer pay frontier-model price for
narration and pattern-matching, with Sonnet reserved where light reasoning helps.

---

## In Progress

_RM-088 (`audit-grounding`) shipped in v1.69.0. **Cluster 16** (manager-multiplier) is **complete on `feat/standards-lookup`** — all implemented & committed, pending merge/release: RM-089 (`mentor`), RM-090 (`onboarding`), RM-091 (`definition-of-done`), RM-092 (`standards`), RM-093 (team `continuous-learning`), RM-094 (`audit-fleet`), RM-095 (`fleet-bootstrap`), RM-096 (`tech-lead` bundle), RM-098 (`map-system` complete-mode deck). ADRs 002–006 recorded. See [research](research/2026-05-30-manager-multiplier.md)._

---

## Completed / Rejected

| ID | Title | Resolution | Date |
|----|-------|------------|------|
| RM-111 | `audit-verification` — verification signal closing the RM-088-deferred failure modes; zero-LLM `verification-check` Stop hook (code-diff gate, transcript run-evidence scan, deterministic missing-file `unresolved-reference`) + cheap-tier `unverified-completion-claim` skill on demand; signal-only | completed → [Spec](specs/audit-verification.md), #134 | 2026-05-31 |
| RM-106 | Knowledge-root registry — defaults file + loader + `octopus kr` subcommand (list/meta/nodes/links/archive); ADR-009 config scoping, ADR-010 hygiene boundary | completed → [Spec](specs/knowledge-root-registry.md), #120 | 2026-05-31 |
| RM-107 | `knowledge-hygiene` — hybrid audit over any knowledge root (staleness/broken-link/orphan/archive-drift + `--gaps`, reversible `--fix`); deterministic core + `octopus hygiene` + SKILL.md; ADR-010 plan-backlog supersession | completed → [Spec](specs/knowledge-hygiene.md), #123 | 2026-05-31 |
| RM-108 | `knowledge-synthesize` — hybrid engine surfacing cross-node connections (shared-target / co-mention / `--node` lexical-overlap); language-neutral entity core, contradiction judged by the SKILL.md; `octopus synthesize` | completed → [Spec](specs/knowledge-synthesize.md), #126 | 2026-05-31 |
| RM-109 | `knowledge-briefing` — proactive cadence summary (change-delta since a per-root user-scoped watermark, composing hygiene/synthesize); `--daily` advances, `--weekly` window-only; grounded cheap-tier narration; `octopus briefing` | completed → [Spec](specs/knowledge-briefing.md), #128 | 2026-05-31 |
| RM-110 | `consigliere-lens` — wrapper reframing the engines through the consigliere lens over the private workspace (`octopus lens` surfaces playbook + political-risk; opus voice; read-only ADR-007); closes Cluster 19 | completed → [Spec](specs/consigliere-lens.md), #130 | 2026-05-31 |
| RM-001 | Pre-approved permissions in the manifest | completed → [Spec](specs/permissions-manifest.md) | 2026-03-30 |
| RM-002 | PostCompact hook | completed → [Spec](specs/postcompact-hook.md) | 2026-03-30 |
| RM-003 | Claude-Specific Behavior in CLAUDE.md | completed → [Spec](specs/claude-specific-behavior.md) | 2026-03-30 |
| RM-004 | Effort Level in the manifest | completed → [Spec](specs/effort-level-manifest.md) | 2026-03-30 |
| RM-005 | Language rules — behavioral detection + per-project override | completed → [Spec](specs/language-rules.md) | 2026-04-18 |
| RM-006 | Add `tools:` field to role frontmatter | completed → [Spec](specs/tools-field-frontmatter.md) | 2026-04-18 |
| RM-007 | Octopus CLI Tool | completed → [Spec](specs/octopus-cli-tool.md) · [RFC](rfcs/octopus-cli-tool.md) | 2026-04-18 |
| RM-008 | Setup UX unification (shared vocabulary, TUI dispatch, step descriptions) | completed → [Spec](specs/setup-ux-unification.md) | 2026-04-18 |
| RM-009 | GPG-signed release verification | completed → [Spec](specs/signed-releases.md) | 2026-04-18 |
| RM-010 | ~~`octopus migrate` helper~~ | rejected — submodule mode removed in v1.0.0; no migration destination remains | 2026-04-18 |
| RM-011 | Worktree isolation in agents | completed → [Spec](specs/worktree-isolation.md) | 2026-04-18 |
| RM-012 | Auto mode (permissionMode) in the manifest | completed → [Spec](specs/auto-mode.md) | 2026-04-18 |
| RM-013 | Auto-memory + auto-dream in the manifest | completed → [Spec](specs/memory-dream.md) | 2026-04-18 |
| RM-014 | Sandboxing in the manifest | completed → [Spec](specs/sandbox.md) | 2026-04-18 |
| RM-015 | Output styles in the manifest | completed → [Spec](specs/output-styles.md) | 2026-04-18 |
| RM-016 | GitHub Action scaffolding in the manifest | completed → [Spec](specs/github-action.md) | 2026-04-18 |
| RM-017 | /batch skill | completed → [Spec](specs/batch-skill.md) | 2026-04-18 |
| RM-018 | Install scopes — repo vs user | completed → [Spec](specs/install-scopes.md) | 2026-04-18 |
| RM-019 | Dedup the shim embedded in `install.sh` | completed → [Spec](specs/shim-dedup.md) | 2026-04-18 |
| RM-020 | Release signing pipeline | completed → [Spec](specs/release-signing-pipeline.md) | 2026-04-18 |
| RM-021 | Fix pre-existing test failures | completed → [Spec](specs/test-triage.md) | 2026-04-18 |
| RM-028 | `/octopus:audit-all` — parallel run of quality audits | completed → [Spec](specs/audit-all.md) | 2026-04-19 |
| RM-030 | `implement` skill — universal workflow codified as an active-by-default skill (TDD, plan gate, verification, simplify, commit cadence) | completed → [Spec](specs/implement.md) | 2026-04-19 |
| RM-031 | `debug` skill — universal bug-fix workflow (reproduce, isolate, regression test, document) as an active-by-default skill in `starter` | completed → [Spec](specs/debug.md) | 2026-04-19 |
| RM-032 | `respond-to-review` skill — universal PR-feedback discipline (verify, ask for evidence, separate reasoned/preference, never performative, clarify ambiguity) as an active-by-default skill in `starter` | completed → [Spec](specs/respond-to-review.md) | 2026-04-19 |
| RM-033 | Destructive-action guard hook — PreToolUse/Bash script blocking `rm -rf`, `git push --force`, `DROP TABLE`, `DELETE FROM` without `WHERE`, etc., with `# destructive-guard-ok: <reason>` bypass and `destructiveGuard: false` opt-out | completed → [Spec](specs/destructive-action-guard.md) | 2026-04-19 |
| RM-034 | Task routing — shared decision matrix embedded in `implement` / `debug` / `respond-to-review` via canonical fragment at `skills/_shared/task-routing.md`, with drift-prevention test | completed → [Spec](specs/task-routing.md) | 2026-04-20 |
| RM-024 | Dedup shared preambles into `skills/_shared/audit-output-format.md` (3 audit skills referenced shared conventions) | completed → [Spec](specs/audit-output-format.md) | 2026-04-20 |
| RM-023 | `/octopus:compress-skill` — per-skill compression pass with human-approved diff, deterministic cleanup + optional LLM rewrite, invariants on frontmatter/headings/code blocks/test anchors | completed → [Spec](specs/compress-skill.md) | 2026-04-20 |
| RM-035 | `/octopus:doc-design` — interactive spec-design session filling Design, Implementation Plan, Testing, and adaptive (Non-Goals / Risks / Migration) sections via a one-question-at-a-time conversation; HARD-GATE against writing code; chained from `/octopus:doc-spec` | completed → [Spec](specs/doc-design-command.md) | 2026-04-21 |
| RM-036 | `/octopus:doc-plan` — reads a completed spec and writes `docs/plans/<slug>.md` (bite-sized, TDD-style, matches superpowers:writing-plans vocabulary); adaptive "too big / too small" task decomposition; HARD-GATE against writing code; docs-only branch auto-created when starting from main | completed → [Spec](specs/doc-plan-command.md) | 2026-04-21 |
| RM-037 | `/octopus:implement` gains a `--plan` walker mode that executes a plan file task-by-task, dispatching the existing single-task TDD loop per task, pausing for human review between tasks, flipping checkboxes in place for resume, and closing Cluster 5 | completed → [Spec](specs/implement-plan-walker.md) | 2026-04-21 |
| RM-022 | Lazy skill activation via `triggers:` frontmatter — path/keyword/tool evaluation at setup time in `concatenate_from_manifest`; non-matching skills replaced with 3-line stub; 6 domain-specific skills annotated | completed → [Spec](specs/lazy-skill-activation.md) | 2026-04-22 |
| RM-025 | Pre-LLM deterministic audit pass — shared fragment `_shared/audit-pre-pass.md` + `pre_pass:` frontmatter block; 4-step protocol (candidate files → early exit → line filter → scoped diff) wired into all 4 audit skills | completed → [Spec](specs/pre-llm-audit-pass.md) | 2026-04-22 |
| RM-026 | Audit output cache — content-keyed (`sha256(diff + SKILL.md)`) protocol in `skills/_shared/audit-cache.md`; cache check before inspection, cache write after output; `.gitignore` guard | completed → [Spec](specs/audit-output-cache.md) | 2026-04-22 |
| RM-027 | Skill impact table in Full-mode wizard — `_skill_impact_table()` in `setup-wizard.sh` shows lines and ~tokens per selected skill after multiselect | completed | 2026-04-22 |
| RM-029 | Post-merge audit hook — `pre-push-audit-suggest.sh` + `cli/lib/audit-map.sh` map diff to relevant audits; advisory only, never blocks; installed by setup when `workflow: true` + audit skill present | completed → [Spec](specs/post-merge-audit-hook.md) | 2026-04-22 |
| RM-039 | Bundles setup — declarative YAML bundle files (`bundles/<name>.yml`), `expand_bundles()` preprocessing in `setup.sh`, Quick-mode persona mini-wizard in `setup-wizard.sh`, 7 curated bundles (starter, quality-gates, growth, docs-discipline, cross-stack, dotnet-api, node-api) | completed → [Spec](specs/bundles-setup.md) | 2026-04-19 |
| RM-040 | Hook injection idempotency — `deliver_hooks()` merges by hook `id` instead of full replace; re-running `octopus setup` preserves manually added hooks | completed | 2026-04-22 |
| RM-041 | Lazy activation for remaining 8 skills — `triggers:` frontmatter added to `audit-all`, `backend-patterns`, `batch`, `compress-skill`, `continuous-learning`, `launch-feature`, `plan-backlog`, `launch-release` | completed | 2026-04-22 |
| RM-042 | `--dry-run` mode for `octopus setup` — `OCTOPUS_DRY_RUN` guard in every `deliver_*()` function prints `[dry-run] would …` without writing; `tests/test_dry_run.sh` with 16 cases | completed | 2026-04-22 |
| RM-043 | `octopus uninstall` — guided teardown removing symlinks, agent files, slash commands, hooks/permissions from `settings.json`, gitignore entries; optional removal of `.env.octopus`, GitHub Action, manifest | completed | 2026-04-22 |
| RM-038 | `social-media` role — Senior Social Media Strategist persona with platform-native X/Instagram copy, approval-gated publishing, visual asset briefs, and evidence hierarchy; `scripts/x_post.py` for local credential-safe publishing | completed → [Spec](specs/social-media-role.md) | 2026-04-04 |
| RM-045 | Typeahead autocomplete for skills in command bar | completed → PR #92 | 2026-04-23 |
| RM-046 | Real-time scrollable log panel (RichLog) | completed → PR #92 | 2026-04-23 |
| RM-047 | Animated status indicator in agent roster | completed → PR #92 | 2026-04-23 |
| RM-048 | Wire Scheduler into app — dispatch scheduled tasks | completed → PR #92 | 2026-04-23 |
| RM-049 | Task `failed` state via exit code capture | completed → PR #92 | 2026-04-23 |
| RM-050 | Log viewer for completed tasks | completed → PR #92 | 2026-04-23 |
| RM-051 | Queue cleanup — auto-dequeue done/failed tasks | completed → PR #92 | 2026-04-23 |
| RM-052 | Worktree isolation per agent | completed → PR #92 | 2026-04-23 |
| RM-044 | `octopus control` TUI dashboard — agent roster, task queue, scheduler, live logs, worktree isolation | completed → [Spec](specs/octopus-control.md) | 2026-04-23 |
| RM-053 | Pipeline runner — enriched plan format, `PipelineRunner` DAG executor, `octopus run` entry point | completed → v1.25.0 | 2026-04-24 |
| RM-054 | Control & Run UX Overhaul — `octopus ask`, `@role:` prefill, mini-feed roster, cursor-focus output | completed → v1.26.0 | 2026-04-24 |
| RM-055 | Agent reply via `--resume` — session capture, `[r]` keybinding, `launch_resume()`, reply in log | completed → v1.27.0 | 2026-04-24 |
| RM-056 | Control polish (v1.28–v1.30) — animated queue spinner, output panel expanded, `--dangerously-skip-permissions`, zombie process fix, awaiting-reply roster state, multi-task queue per agent with `+N queued` badge | completed → v1.28.0–v1.30.0 | 2026-04-25 |
| RM-057 | Per-task log files — `<role>-<task-id>.log` with `<role>.log` symlink | completed → v1.31.0 | 2026-04-25 |
| RM-058 | Cancel queued task from TUI — `x` keybind | completed → v1.31.0 | 2026-04-25 |
| RM-059 | Retry failed task from TUI — `e` keybind | completed → v1.31.0 | 2026-04-25 |
| RM-060 | Notification on agent completion — terminal bell + notify-send/osascript | completed → v1.31.0 | 2026-04-25 |
| RM-061 | `octopus ask --reply` — CLI session continuation | completed → v1.31.0 | 2026-04-25 |
| RM-062 | Model override in TUI command bar — `--model opus\|sonnet\|haiku` | completed → v1.31.0 | 2026-04-25 |
| RM-063 | Daemon mode — `octopus control --daemon start/stop/status` | completed → v1.31.0 | 2026-04-25 |
| RM-064 | `content-images` skill — AI image generation for blog covers, Instagram posts, and carousels with social-media agent integration | completed → [Spec](specs/2026-04-27-content-images-skill-design.md) | 2026-04-27 |
| RM-067 | Symlink mode: incluir `.local.md` do `.octopus/rules/` no delivery — `deliver_rules` now symlinks project `.local.md` overrides alongside defaults; live without re-run | completed | 2026-05-16 |
| RM-068 | Personal override layer via `~/.octopus/rules/` — new precedence layer between Octopus defaults and project overrides for both symlink and concatenate modes | completed | 2026-05-16 |
| RM-069 | Workspace/shared repo como fonte de rules — `workspace:` key in `.octopus.yml` adds a team-wide rule layer; precedence: defaults → workspace → personal → project | completed | 2026-05-16 |
| RM-070 | Concatenate mode: git hooks para re-assembly automático — `post-merge`/`post-checkout` hooks detect `.local.md` changes and re-run setup automatically | completed | 2026-05-16 |
| RM-071 | Atualizar manifesto do Copilot para `native_rules: true` — rules now symlinked to `.github/instructions/` as `.instructions.md` files | completed | 2026-05-16 |
| RM-072 | Atualizar manifesto do Codex para `native_rules: true` — rules now symlinked to `.codex/rules/` | completed | 2026-05-16 |
| RM-073 | Setup auto-configura todos os assistentes para apontar para as rules — `concatenate_from_manifest` injects a "## Coding Rules" section with rule paths when `native_rules: true` | completed | 2026-05-16 |
| RM-074 | Bundle-aware formatter hooks — `deliver_hooks` filters by `stacks` field; `.octopus/hooks/hooks.local.json` overrides defaults; `auto-format.sh` dotnet fix | completed | 2026-05-16 |
| RM-065 | `frontend` bundle — `frontend-patterns` + `test-component` skills (reusing `test-e2e`) wired with the `frontend-developer` role; bilingual site docs | completed | 2026-05-27 |
| RM-066 | `fullstack` bundle — `backend` ∪ `frontend` ∪ `audit-contracts` for monorepos; `test-e2e` de-duplicated by the expander | completed | 2026-05-27 |
| RM-075 | `doc-align` skill — interactive grilling against CONTEXT.md glossary and ADRs | completed → v1.45.0 | 2026-05-19 |
| RM-076 | `test-tdd` skill — standalone red-green-refactor loop extracted from `implement` | completed → v1.45.0 | 2026-05-19 |
| RM-077 | `refactor-deepen` skill — find shallow modules and deepening opportunities | completed → v1.45.0 | 2026-05-19 |
| RM-078 | `map-system` skill + command — one-shot domain-language map of unfamiliar code | completed → skill v1.45.0, command v1.46.0 | 2026-05-19 |
| RM-079 | `triage-issues` skill + command — state-machine triage with mandatory AI disclaimer | completed → v1.45.0 | 2026-05-19 |
| RM-080 | `doc-prd` skill + command — synthesise conversation into PRD without re-interview | completed → v1.45.0 | 2026-05-19 |
| RM-081 | `prototype` skill + command — throwaway code answering one design question | completed → v1.45.0 | 2026-05-19 |
| RM-082 | `context-handoff` skill + command — compact session into handoff doc in OS tmp | completed → v1.45.0 | 2026-05-19 |
| RM-083 | `scaffold-skill` skill + command — create new Octopus skills with bundle registration | completed → skill v1.45.0, command v1.48.0 | 2026-05-19 |
| RM-084 | `interview` skill + command — one-question-at-a-time requirements walkthrough | completed → v1.47.0 | 2026-05-19 |
| RM-085 | `doc-subcontext` skill + command — subdirectory CLAUDE.md tooling | completed → v1.50.0 | 2026-05-19 |
| RM-086 | Stop hook for CLAUDE.md / knowledge update proposals + `/octopus:review-proposals` | completed → v1.51.0 | 2026-05-19 |
| RM-087 | `audit-config` skill + command — configuration freshness audit | completed → v1.50.0 | 2026-05-19 |
| RM-088 | `audit-grounding` skill + `grounding-check` Stop hook — signal-only divergence from the source of truth (invented conventions, unsupported domain facts) | completed → v1.69.0 | 2026-05-30 |
| RM-161 | `doc-api` skill + command — on-demand, integrator-facing API contract-fidelity validator and doc generator (code ↔ OpenAPI ↔ business knowledge from ADRs/specs/system-maps); per-version scoping; `--write` updates `openapi.yaml` + integrator reference behind a confirm gate; reuses `audit-grounding`; `docs` bundle; not in `audit-all` | completed → v1.89.0 | 2026-07-18 |
| RM-162 | `doc-api` Assess & Plan flow — `--write` becomes an interactive per-artifact plan (`correct` / `recreate` / `create` / `skip`) over spec + integrator reference, derived from the four checks; `create`-from-scratch is first-class; `breaking` annotates the chosen action before it is applied; validate mode gains a read-only Improvement Plan preview | completed → v1.90.0 | 2026-07-24 |

---

### Cluster 28 — Windows installer parity & hardening

_Proposed (added 2026-07-26). Follow-ups from the Windows installer repair (#212, v1.90.1) and the RM-019 shim-parity refactor (#213, v1.90.2). `install.ps1` now mirrors `install.sh`'s release contract and ships `bin/octopus.ps1` + `octopus.cmd`, but two gaps remain: the Windows delegator shims get no drift signal on `octopus update` (bash-driven, can't see the PowerShell-side bin dir), and `install.ps1` has no behavioral coverage because there is no pwsh/Windows in CI — the invariants test is static-only._

### RM-163 — `octopus doctor` drift-check for stale Windows shims

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-07-26

`octopus update` is bash-driven and never refreshes the Windows delegator shims
(`$BinDir/octopus.ps1` + `octopus.cmd`); if the delegation contract changes
(bash discovery / path translation), a stale shim keeps running silently. Add a
`doctor` check that compares the installed shims against
`current/bin/octopus.{ps1,cmd}` and advises re-running `install.ps1` on drift.
Detection-only — self-heal is out of scope (doctor runs under bash and does not
know the PowerShell-side bin dir).

**Rationale:** Closes the one residual gap of RM-019 Windows parity surfaced in
review — the drift is real but currently undocumented and unobservable.

### RM-164 — pwsh CI job for end-to-end `install.ps1` coverage

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-07-26

`tests/test_install_ps1_invariants.sh` is static-only (greps source) because
there is no pwsh/Windows in CI. Add a job that runs the installer end-to-end
under `pwsh` against a `file://` `OCTOPUS_INSTALL_ENDPOINT` fixture (mirroring
`tests/test_installer.sh`), exercising download → checksum → extract → shim
copy → metadata; the bash-delegation tail legitimately stays static.

**Rationale:** Moves the highest-risk path (download / verify / copy) from
grep-asserted to behaviorally verified; pwsh Core runs on Linux, so no Windows
runner is strictly required.

---

### Cluster 29 — Reasoning pressure-test coverage

_Proposed (added 2026-08-01). Audit of Octopus against the classic critical-thinking
techniques found two already covered and two missing. **First-principles** ships as
the `council` advisor of that name (`skills/council/SKILL.md:76`); **red-team** ships
twice over — the whole `council` for ideas, `roles/security.md:97` threat modeling for
code. **Pre-mortem** and **steel man** have no home. `roles/mentor.md:45` deliberately
rejects the ELI5 register ("explain to a capable peer, never condescend"), so that one
is a design decision, not a gap._

_The two items land differently on purpose: pre-mortem **reuses** the council engine
(five divergent lenses map cleanly onto five distinct failure modes), so it is a flag;
steel man reuses **nothing** from it (no divergence to arbitrate, no synthesis to
perform), so it needs its own home._

### RM-165 — `council --pre-mortem` — prospective-hindsight reframe

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented — completed → v1.94.0 (#221, 2026-08-02)
- **Added:** 2026-08-01

Add a `--pre-mortem` flag to `council` that reframes the Phase 1 framed question as a
post-failure autopsy ("it is six months from now and this failed — explain why")
instead of an open decision. Phases 2–3 are untouched: the five existing lenses each
surface a structurally different failure mode — Contrarian the fatal flaw, First
Principles the wrong problem solved, Expansionist the missed window, Outsider the
proposition nobody understood, Executor the first step that never shipped. Phase 4
branches to a pre-mortem verdict shape: failure modes ranked by likelihood × impact,
each with a mitigation and a tripwire, replacing the
`Agrees / Clashes / Blind Spots / Recommendation / One Thing` headings.

Discovery is the flag's weak point — someone wanting a pre-mortem before a launch does
not think "convene a council". Mitigate by extending `triggers.keywords` with
`"pre-mortem"`, `"what could go wrong"`, `"before we launch"`, `"how might this fail"`.

**Rationale:** A separate skill would duplicate ~200 lines of protocol (parallel
dispatch, A–E anonymisation, chairman synthesis) to change one framing paragraph and a
set of headings. The `--transcript` flag already establishes the pattern.

### RM-166 — `steelman` skill — build the strongest case against your own position

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** implemented
- **Added:** 2026-08-01

A standalone skill that constructs the **strongest** version of the opposing argument —
distinct from attacking the idea, which is what `council`'s Contrarian and the
devil's-advocate framing already do. Protocol:

1. **Extract the real position** — what is actually being defended is rarely what was
   stated; steel-manning the wrong position makes the whole exercise noise.
2. **Find the genuine opposition** — the strong contrary, not the convenient strawman.
3. **Build the maximal case** — best available evidence, best framing, the most
   competent critic who would plausibly exist.
4. **Separate what bites from what is rhetoric** — not every strong point is lethal.
5. **Survival test** — "what would you have to believe for your position to still
   stand?" This is where the real weakness surfaces.
6. **Return two buckets** — what demands an answer vs. what can be conceded without
   losing the thesis.

Bundle: `workflow-extras`, alongside `council` — both are situational reasoning
pressure-tests, not per-task work. The skill's primary surface is standalone
(`/octopus:steelman <argument>`), for sharpening a position with no ADR or PR in sight.
One call site reuses the same definition rather than restating it, following the
`audit-all` composer precedent (`skills/audit-all/SKILL.md:60`, "Do not copy"):

- `doc-adr` — `templates/adr.md:22` `## Alternatives Considered` and
  `skills/doc-adr/SKILL.md:112` ask for rejected alternatives, but recording a
  rejection is not steel-manning it; in practice the section degrades to chaff
  ("considered X, too complex"). Require the strong form before the rejection.

`respond-to-review` was evaluated as a second call site and **deliberately excluded**.
Rule 3 (`SKILL.md:57`) would have supplied a clean gate — steel man serves only the
push-back bucket, ~1–2 threads per PR — but the flow already carries diff + comments +
threads, and PR feedback is not where the team wants the extra step. Reviewers who want
it can invoke the skill standalone.

**Invocation — subagent dispatch behind a conditional gate**, applying RM-125
(`skills/audit-all/SKILL.md`: an audit with no domain-matching files is not
dispatched, because "spawning it only burns tokens"). `doc-adr` already owns the gate —
it knows which alternative it is rejecting — so no new heuristic is needed.

Estimated cost (skill sized against `prototype` ~1.1k tok and `interview` ~1.6k tok, so
~1.4k; per-dispatch overhead is an estimate, not instrumented):

| Path | Dispatches | Cost |
|---|---|---|
| `doc-adr`, gated | 1 (the alternative actually being rejected) | ~6k |
| `doc-adr`, ungated (per alternative) | 2–4 | 15–30k |

Inline (reading the skill into the calling context) costs ~1.4k once per session and
does not multiply, but pays that cost **even when unused** — and the common case is an
ADR with no alternative worth steel-manning. For scale, a full `council` run is 11
dispatches; a gated steel man is ~1/10 of that.

**Resolved at implementation — inline, and the measurement was not the deciding
input.** The open question asked for one instrumented dispatch before choosing
subagent vs inline. It was closed on **consistency of execution** instead, which
decides ahead of cost:

- The primary surface is standalone, where the skill runs in the main context like
  every other Octopus prompt-skill. Dispatching the *same* skill from `doc-adr` would
  give it two execution shapes, and the protocol would have to be written for both.
- The `audit-all` precedent does not transfer: it dispatches because each audit sweeps
  a different file subset and the work parallelises. Steel man inside `doc-adr` is one
  piece of reasoning over context already present in an interactive session.
- The output has to become prose in `## Alternatives Considered`; reintegrating a
  subagent's returned text is strictly more work than producing it in place.

For the record, the cost picture was genuinely marginal — inline ~1.4k per session
even when unused, versus ~6k per dispatch when it fires, with break-even around a 23%
usage rate on an uninstrumented per-dispatch estimate. The measurement would only have
flipped the answer if cost were the dominant criterion, and it was not.

**Naming:** `steelman` as a single-word verb, per the `<verb>` foundational-action form
in `skills/scaffold-skill/REFERENCE.md:97` (`debug`, `implement`, `prototype`).
`steel-man` was rejected — the hyphen is orthographic rather than structural and
implies a `steel-*` family that does not exist. `challenge-argument` / `oppose-position`
fit the `<verb>-<noun>` form but connote attacking, which is precisely the distinction
the skill exists to preserve; `test-argument` collides with the `test-*` family;
`pressure-test` would steal `council`'s existing trigger keywords. Jargon opacity is
carried by the `description` plus `triggers.keywords` (`"steel man"`,
`"strongest counterargument"`, `"best case against"`, `"argue the other side"`,
`"where is my reasoning weak"`) — the same trade `consigliere` already makes.
Zero-jargon fallback: `build-counter-case`.

**Rationale:** The capability's home and its injection points are different questions —
binding it only to ADR and PR-review makes it unreachable whenever the trigger is
neither. One canonical definition, three entry points.

---

### Cluster 30 — Growth copy reads as AI-generated

_Proposed (added 2026-08-02). Reported from the outside: the `growth` bundle's output
(`launch-feature`, `launch-release`, `marketer`) is visibly machine-written. The
diagnosis is not that the voice work is missing — v1.93.0 shipped
`skills/_shared/substance-voice.md` plus `substance-lint.sh`, and they are sound. They
just police a **different axis**: hype and manufactured urgency, not the tells that
mark text as LLM output. A passage can clear the substance gate completely and still
announce itself in the first line._

_Demonstrated: a sample carrying `testament`, `pivotal moment`, `serves as`,
`underscoring`, `not just X — it's Y`, `Additionally`, `delves`, `intricate interplay`,
bold inline-header lists, a rule of three, `Industry observers have noted`,
`Despite these challenges` and `The future looks bright` returns
`substance-lint: clean`. None of those terms is hype or FOMO, so nothing fires._

_Reference catalogue: [blader/humanizer](https://github.com/blader/humanizer) — 33
patterns across content, language and style, derived from
[Wikipedia:Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing)
(WikiProject AI Cleanup). Note it also carries two things Octopus has nowhere: voice
calibration from real writing samples, and a rewrite→audit→rewrite double pass. One
overlap already exists — `substance-voice.md`'s "Never fabricate a number" is the
no-fabrication rule._

### RM-167 — `_shared/human-voice.md` + an anti-tell class in `substance-lint`

- **Priority:** 🔴 High
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-08-02

Add a sibling fragment to `substance-voice.md` covering the second axis, and extend the
lint with a second pattern class. Leave the existing anti-hype rules untouched — that
axis is solved; this one is missing.

Fragment scope — the subset of the 33 that actually bites in product copy: significance
inflation (`testament`, `pivotal`, `marks a shift`), copula avoidance (`serves as`,
`stands as`, `boasts`), negative parallelism (`not just X, it's Y`), superficial `-ing`
tails (`underscoring`, `highlighting`, `fostering`), bold inline-header lists, AI
vocabulary (`Additionally`, `delve`, `intricate`, `landscape`, `leverage`), and generic
positive conclusions.

`substance-lint.sh` already has the scan mechanics, `--strict`, and file:line reporting
— what is missing is the second `PATTERN`. These constructions are as regex-detectable
as hype: `testament|pivotal|serves as|underscor|delve|intricate|Additionally,|not just
.* it.s|Despite these challenges|future looks bright`. Report the two classes under
separate labels so a hype hit and a tell hit stay distinguishable.

**Rationale:** The gate that exists cannot see the problem being reported. Everything
else in this cluster is downstream of having a rule to point at.

### RM-168 — Stop the templates from hardcoding the tells

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-08-02

The rule of three is not the model drifting — the **form requires it**. Every
LinkedIn post ships exactly three bullets, every Instagram caption exactly three
values, every landing page exactly three:

| File | Line |
|---|---|
| `skills/launch-feature/templates/channels/instagram.md` | 19 — `✔ {{VALUE_3}}` |
| `skills/launch-feature/templates/channels/linkedin.md` | 19 — `- {{POINT_3}}` |
| `skills/launch-feature/templates/channels/landing-copy.md` | 21 — `- {{BULLET_3}}` |
| `skills/launch-feature/templates/caption-templates.md` | 14, 31 |

Replace the fixed slots with a variable count (`{{POINTS_2_TO_4}}`) plus an instruction
to vary it per post, and drop the hardcoded `✔` decoration
(`instagram.md:17-19`, `caption-templates.md:12-14` — pattern 17, emoji).

Also loosen the single skeleton. `templates/voice.md` prescribes
Hook → Context → Mechanism → Outcome → CTA for *every* post, and
`channels/x.md` fixes 8 tweets with an assigned role each. Even with every sentence
clean, uniform structure across every channel and every launch reads as machine
cadence — the "soulless writing" failure, distinct from any individual pattern. Allow a
post to open on the number, on the objection, or on a flat sentence.

**Rationale:** Highest impact for the effort in this cluster. No prompt-level guidance
can avoid a pattern the form mandates, so this has to be fixed in the templates before
any rule about it can hold.

### RM-169 — Anti-tell audit pass before a launch kit closes

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-08-02

`launch-release` already runs a pre-publish self-check, but it checks *substance*.
Add the humanizer's audit step to both launch skills: after the copy is drafted, ask
the literal question — "what makes this obviously AI-generated?" — answer it briefly,
then revise. The single-pass rewrite is what leaves the tells in; the value of the
double pass is that the second look is adversarial rather than generative.

Depends on RM-167 for the vocabulary to audit against.

**Rationale:** Rules catch what an author remembers to check. An explicit audit prompt
catches what they do not.

---

### Cluster 31 — Review-engine parity (deterministic detection layer)

_Proposed (added 2026-08-03). Comparison against
[alibaba/open-code-review](https://github.com/alibaba/open-code-review) (Apache-2.0, a Go
CLI derived from an internal reviewer that served thousands of engineers for two years).
The split is clean and worth stating before the items: Octopus is ahead on **review
governance** — roles with merge authority (`architect`/`dba`/`security`), the data-layer
dual gate, BLOCKING-vs-ADVISORY, domain routing into business risk (`audit-money`,
`audit-tenant`, `audit-contracts`), model tiering, and the fact that review sits inside a
lifecycle (dev-flow → commit → pr-open → release). OCR only emits comments; it decides
nothing. But it is ahead on the **detection engine**, and every item below is from that
side._

_The root difference: their determinism is compiled, ours is prose.
`skills/_shared/audit-pre-pass.md` and `audit-cache.md` describe file selection and
caching as protocols the model is asked to follow; OCR does the same work in code, before
any model call. Everything downstream — position accuracy, false-positive filtering,
bundling, rule matching — follows from that._

_Estimates below are order-of-magnitude, not measured. "Added tokens" is per review run,
relative to a current mid-size fan-out (~30–60k tokens); "Runtime" is added wall-clock per
run; "Effort" is implementation, in person-days for one engineer with an agent._

| RM | Item | Effort | Added tokens | Runtime | External dep |
|----|------|--------|--------------|---------|--------------|
| RM-170 | Anchor verification — every finding's `path:line` proven against the diff | low (1–2d) | ~0 (bash); net negative | +2–5s | none |
| RM-171 | Reflection pass — adversarial false-positive filter before the report is emitted | medium (2–4d) | +10–20% (~4–8k) | +20–60s | none |
| RM-172 | Compile the pre-pass and cache protocols into `cli/lib/` | medium (3–5d) | **~−5% measured** (~590 tok/audit) | −5–15s | none |
| RM-173 | Size-based bundling inside the domain fan-out | medium (4–6d) | +5% overhead, unblocks large diffs | −30–50% wall-clock on big diffs | none |
| RM-174 | Data-driven rule catalogue, matched by path and language | high (8–12d) | **−10–25%** once rules replace prose | neutral | rule seed corpus (licence check) |
| RM-175 | Review evaluation harness with annotated ground truth | high (10–15d + ongoing) | n/a per review; ~500k–2M per bench round | hours per round | **yes** — annotated PR corpus, API budget |
| RM-176 | Persist review sessions; `--json` and `--severity` output | medium (3–4d) | ~0 | ~0 | none |
| RM-177 | Headless review in CI (GitHub Action) | high (6–10d) | +1 full review per PR | 3–10 min/PR | **yes** — API key, billing, repo secrets |
| RM-178 | Full-file scan mode (no git history) | medium (4–6d) | **very high** (repo-scale) | 10–40 min | none |

Dependency order: RM-170 → RM-171 (a reflection pass that cannot trust its own anchors is
filtering noise with noise). RM-175 gates the value of RM-171 and RM-174 — without
measurement, a precision change is a belief. RM-172 is independent and should go first on
cost grounds alone.

### RM-170 — Anchor verification for review findings

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** implemented — [Spec](specs/review-anchor-verification.md), #226
- **Added:** 2026-08-03

Every finding in a `codereview` / `pr-review` report cites `path:line`, and that citation
is written from the model's head — nothing checks it. OCR treats this as a first-class
failure mode ("position drift") and ships an **external positioning module** that resolves
the location outside the agent.

Deterministic version for Octopus: after Phase 4 aggregation and before the report is
printed or posted, run each finding through a check — does the file exist at that ref, is
the line within the file's length, and does the line fall inside a hunk this diff actually
touched? A finding that fails demotes to QUESTION with `[origin: …] unanchored` rather
than being silently reported at the wrong place. Reuse the diff already computed in
Phase 1; no second `git diff`.

- **Token cost:** none — pure bash over the report and the cached diff. Net negative in
  practice, since a demoted finding stops generating follow-up reads.
- **Runtime:** +2–5s per review.
- **External deps:** none (`git`, `awk`).

**Benefits:**

- **Reviewer time back.** A reviewer who opens the wrong file to check a finding pays
  the full cost of a real finding for nothing. This is the most common way review
  output wastes a senior's afternoon.
- **Unblocks inline PR comments.** Posting a finding on its line
  (`gh api .../comments` with `line` + `side`) requires an anchor the API will accept —
  today a bad line number is a failed API call or a comment on unrelated code, so
  `pr-review` can only post one aggregated blob. With anchors proven, per-finding inline
  comments become safe to ship.
- **Turns a hallucination into a labelled one.** An invented location currently arrives
  indistinguishable from a real one. `unanchored` makes the failure legible instead of
  plausible.
- **Makes automatic scoring possible.** RM-175 can only count a hit if the finding lands
  on the annotated line; without anchors, every benchmark run needs a human to adjudicate
  matches.

**Rationale:** A wrong line number is the most visible failure a reviewer can produce and
the cheapest to prevent. It also gates RM-171 — filtering findings is meaningless while
the findings point at the wrong code.

### RM-171 — Reflection pass: filter false positives before emitting

- **Priority:** 🔴 High
- **Effort:** medium
- **Status:** implemented — [Spec](specs/review-reflection-pass.md), #230
- **Added:** 2026-08-03

OCR runs a **comment-reflection module** — a dedicated pass whose only job is to kill
false positives, and it is the mechanism behind their deliberate precision-over-recall
trade. Octopus has `audit-grounding` and `audit-verification`, but both are signal-only
and run *after* the fact; neither stands between a finding and the PR comment.

Add a Phase 4.5 between aggregation and report: each finding is re-read adversarially
against its anchored code (RM-170), with the burden of proof on the finding. Send the
findings plus their anchored hunks, **not** the whole diff — that is what keeps this
affordable. Run it on Sonnet (mechanical adjudication, not architecture). A finding that
does not survive is dropped with a one-line reason kept in the session record (RM-176), so
the filter is auditable rather than a black hole.

- **Token cost:** +10–20% of a review run (~4–8k on a mid-size diff), bounded by finding
  count rather than diff size.
- **Runtime:** +20–60s (one extra LLM call, parallelisable per finding).
- **External deps:** none.

**Benefits:**

- **Makes the Phase 5 commit block defensible.** `codereview` already blocks a commit on
  any open BLOCKING finding. A false BLOCKING therefore stops real work — and the fastest
  way to teach a team to bypass the gate is to block them wrongly once. Precision is a
  precondition for having an automated gate at all, not a refinement of one.
- **Lowers triage cost, which is where review actually gets abandoned.** Twelve findings
  where four are noise costs more than four findings, because every one must be read and
  dismissed by a human who cannot tell them apart in advance.
- **Auditable filtering.** The discard reason is recorded (RM-176), so an over-aggressive
  filter is visible and tunable rather than a silent hole in coverage.
- **Prerequisite for unattended review.** A CI reviewer (RM-177) with a high false-positive
  rate gets muted within two weeks, and then the spend continues with the value gone.

**Rationale:** Reviewer trust is spent by the first confident wrong finding, not earned by
the tenth right one. Depends on RM-170; its value is unprovable without RM-175.

### RM-172 — Compile the pre-pass and cache protocols into `cli/lib/`

- **Priority:** 🔴 High
- **Effort:** medium
- **Status:** implemented — [Spec](specs/audit-pre-pass-compiled.md), #225
- **Added:** 2026-08-03

`skills/_shared/audit-pre-pass.md` (41 lines) and `audit-cache.md` (52 lines) are loaded
into every dispatched `audit-*` sub-agent and describe work that is entirely mechanical:
`git diff --name-only | grep -E <pattern>`, an early exit, a line filter, a
`sha256sum`-keyed cache lookup. The model is asked to run them faithfully every time. OCR
does the equivalent in a binary — file selection and bundling are guaranteed, not
requested.

Move both into `cli/lib/` as executable steps that read `pre_pass.file_patterns`,
`pre_pass.line_patterns` and the skill hash from the frontmatter the skills already
declare, and hand the sub-agent a scoped diff plus a cache verdict. The skills keep a
one-line reference instead of the protocol body. `cli/lib/audit-map.sh` and
`tests/test_audit_output_cache.sh` already establish the pattern and the contract.

- **Token cost:** **~−5% measured** (originally projected −8–15%). See the correction
  below.
- **Runtime:** −5–15s (bash beats a model reasoning about `grep`).
- **External deps:** none.

**Correction (2026-08-04, on implementation):** the −8–15% projection assumed ~1.2k tokens
of protocol per dispatched audit. The fragments are **658** (`audit-pre-pass.md` 1,273 B,
`audit-cache.md` 1,361 B), and each skill's File Discovery section grew ~67 tokens to
carry the new call — so the net is **~590 tokens per dispatched audit**, ~2.4k per review
with four audits matched. That is roughly **5%** of a mid-size run, not 8–15%.

The structural saving is larger and remains **unmeasured**: on `skip` and `cached` no
sub-agent is spawned at all, avoiding a system prompt, tool definitions, the model's
reasoning and its output — all well beyond 658 tokens. Quantifying it needs the
instrumented end-to-end review from RM-175. Until then the honest claim is ~5% measured on
static text, with the structural saving real but unquantified. See
[Spec](specs/audit-pre-pass-compiled.md).

**Benefits:**

- **The cache stops being optional.** The saving from `audit-cache.md` today is conditional
  on the model choosing to compute the key and check the file. Compiled, a repeat review of
  an unchanged diff costs a `sha256sum` instead of a model call — the largest single
  saving in the cluster, and it applies to the re-review loop (fix, re-run) that happens
  several times per PR.
- **Early exit becomes guaranteed.** A dispatched audit whose domain has no matching files
  should cost nothing. Today it costs a sub-agent spin-up plus the protocol read before the
  model concludes there is nothing to do.
- **One place to change.** Protocol edits currently have to hold across every skill that
  embeds them, with drift invisible until an audit behaves differently from its siblings.
- **Testable as behaviour.** `tests/test_audit_output_cache.sh` can assert what the code
  does; against prose it can only assert that the text still says it.

**Rationale:** The cheapest item in the cluster and the only one that pays for itself
immediately. It also converts "the pre-pass usually runs" into "the pre-pass ran".

### RM-173 — Size-based bundling inside the domain fan-out

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-08-03

The Phase 1 matrix fans out by **risk domain** — better than OCR on that axis, since it
routes to business risk no generic ruleset detects. But it does not fan out by **size**: a
400-file change that matches only `audit-tenant` goes to a single sub-agent, and the
Phase 0 size gate only decides single-pass vs fan-out, never how wide the fan-out is.

OCR's answer is bundling — group related files into review units, one isolated sub-agent
each, concurrent. Port the second half of that: after the domain match, if a domain's file
subset exceeds a threshold (~40 files or ~2k changed lines), split it into bundles grouped
by directory proximity and shared imports, dispatch one sub-agent per bundle, and merge
their findings under the same origin before Phase 4.

- **Token cost:** +~5% coordination overhead; the real effect is making large reviews
  possible at all instead of degrading silently near the context limit.
- **Runtime:** −30–50% wall-clock on large diffs (concurrency), unchanged on small ones.
- **External deps:** none.

**Benefits:**

- **Removes a silent failure mode.** A domain subset that overflows the context window does
  not error — it produces a shorter report. The review looks like it passed. This is the
  worst class of bug a quality gate can have, and it fires precisely on the migrations,
  refactors and vendor bumps that carry the most risk.
- **Coverage becomes reportable.** Bundles make "which files were actually reviewed" a
  known list, so a partial review can say so instead of implying completeness.
- **Large PRs re-enter the normal loop.** A 20-minute serial review gets deferred; a
  6-minute concurrent one gets run.
- **Keeps the domain routing intact.** This adds a second axis under the existing risk
  matrix rather than replacing it with OCR's generic file grouping — the domain skills
  (`audit-money`, `audit-tenant`) still see their own files, just in shards.

**Rationale:** Today a big single-domain PR gets the worst review, which is exactly
backwards from the risk it carries.

### RM-174 — Data-driven rule catalogue matched by path and language

- **Priority:** 🟡 Medium
- **Effort:** high
- **Status:** proposed
- **Added:** 2026-08-03

Octopus rules live as prose inside each `audit-*` SKILL.md. Adding a check means editing
or authoring a skill, and every check in a skill is loaded whether or not the diff can
trigger it. OCR ships a rule catalogue — NPE, thread-safety, XSS, SQL injection across 10+
languages — matched to each file by a template engine with path filtering, so only
applicable rules enter the prompt, and a custom rule is a config entry.

Scope for Octopus: a `rules/catalogue/<language>.yml` format (id, language, path glob,
detection hint, severity, example), a matcher in `cli/lib/` that resolves the applicable
set per file, and injection of only those rules into the sub-agent. The existing
`triggers`/`pre_pass` frontmatter is the precedent for path-based selection.

- **Token cost:** **−10–25%** at steady state — matched rules are shorter than the prose
  they replace and scale with the diff instead of the catalogue. Transitional cost while
  both forms coexist.
- **Runtime:** neutral.
- **External deps:** seeding from a public ruleset (OCR's own is Apache-2.0; Semgrep
  community rules are LGPL-2.1) needs a licence and attribution review before any import.
  Authoring from scratch has no dependency.

**Benefits:**

- **The team can extend review without authoring skills.** This is the manager-multiplier
  payoff (Cluster 16): an engineer who just debugged a production incident can add the rule
  that would have caught it, as a YAML entry, in the same PR as the fix. Today that
  requires learning the skill format and touching a shared skill body — a barrier high
  enough that the rule usually never gets written.
- **Rules become fleet assets.** A rule is data, so it can be diffed, reviewed, versioned,
  and distributed across repos by `fleet-bootstrap` — with `audit-fleet` reporting which
  repos are missing which rules. Prose inside a skill cannot be distributed selectively.
- **Cost scales with the diff, not the catalogue.** Adding the 200th rule costs nothing on
  a diff that does not match it. Today every check in a skill is loaded whether or not it
  can fire, which caps how large the catalogue can get.
- **Language coverage without skill sprawl.** New-language support becomes a catalogue
  file rather than a new audit skill or another `cli/lib/adapter-*.sh`.
- **Rules gain provenance.** id, severity and example per rule means a finding can cite
  *which* rule it violated — which is what makes a finding teachable (the `mentor` role)
  instead of merely correct.

**Rationale:** Turns "a new check requires a skill author" into "a new check is a YAML
entry" — the difference between a catalogue the team extends and one only its maintainer
touches.

### RM-175 — Review evaluation harness with annotated ground truth

- **Priority:** 🔴 High
- **Effort:** high
- **Status:** proposed
- **Added:** 2026-08-03

This is the item that makes the others measurable, and the one Octopus most conspicuously
lacks. OCR publishes a benchmark — 50 repos, 200 PRs, 10 languages, 1,505 validated issues
— and reports precision, recall, F1 and token consumption against general-purpose agents.
Octopus `tests/` covers routing, caching, bundles and tiering: mechanics, never accuracy.
Every prompt change to an `audit-*` today is an act of faith.

Build a corpus of PRs with human-annotated findings (start small — 20–30 PRs across the
stacks actually in use), a runner that executes the review pipeline against each at a
pinned ref, and a scorer reporting precision / recall / F1 / tokens per run. Anchor
matching (RM-170) is what makes automatic scoring possible — a finding counts as a hit
only if it lands on the annotated line.

- **Token cost:** not per-review. ~500k–2M output tokens per full benchmark round
  depending on corpus size; run per release, not per PR.
- **Runtime:** hours per round, unattended.
- **External deps:** **yes, and this is the real cost** — the annotated corpus needs human
  judgement (est. 15–25h for the initial set) and cannot be generated by the system under
  test. Plus API budget for the rounds. Public repos avoid any licensing question; using
  internal PRs does not.

**Benefits:**

- **Ends prompt tuning by opinion.** Every change to an `audit-*` body currently ships on
  the author's judgement. With a scorer, a change that sounds better but reviews worse is
  caught before release rather than absorbed silently.
- **Regression protection for quality.** Skill edits, model swaps and the compression pass
  (`compress-skill`) can each quietly degrade detection. Mechanics tests will not notice.
  This is the only thing that would.
- **Proves the savings are free.** RM-172 and RM-174 claim double-digit token cuts. Measured
  alongside F1, the harness distinguishes "cheaper" from "cheaper because it stopped
  looking" — which is otherwise indistinguishable from the outside.
- **Model tiering by evidence.** RM-130 and RM-160 assigned Haiku/Sonnet/Opus by reasoning
  about the work each skill does. A benchmark answers it empirically, and may well show
  some domain audits run fine a tier lower.
- **A number to show.** For fleet adoption, "our reviewer finds X% of known issues" is an
  argument other teams can evaluate; "our reviewer is good" is not.

**Rationale:** Without this, every claim about review quality — including the ones in this
cluster — is unfalsifiable. It is the difference between tuning and guessing.

### RM-176 — Persist review sessions; machine-readable output

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** implemented — [Spec](specs/review-session-record.md), #228
- **Added:** 2026-08-03

**Correction (2026-08-04):** the original entry claimed the review report is ephemeral —
"printed to the user or posted as a PR comment, then gone". That is wrong.
`hooks/stop/review-log-capture.sh` (RM-093) already writes findings to
`.octopus/review-log/<date>.md`. The gap is not that nothing is written; it is **how**.

The hook greps the session transcript for lines carrying a severity token
(`grep -iE '(BLOCKING|ADVISORY|QUESTION)' | head -40`) and appends them as prose grouped
by date, for `continuous-learning` team mode to aggregate across the fleet. That serves
pedagogy, and serves it adequately. As a record of a review it fails in five ways:

- it depends on the finding's **text formatting** — a finding whose severity token is not
  on the same line is not captured;
- it **truncates at 40 findings**, silently;
- it **disappears with the transcript** — soft-skips without `jq`, without a transcript,
  or under a different agent;
- it keeps **no structure**: no origin audit, no `base`/`ref`, no cache key, no anchor,
  no verdict;
- it records **nothing about the run** — which audits skipped, cached, or dispatched — so
  nothing can be resumed from it.

So the item is not "start writing reviews down". It is **emit structured output at the
source** instead of scavenging the transcript afterwards.

Minimum useful version: write each run to `.octopus/reviews/<ref>-<timestamp>.json`
(findings with origin, severity, anchor from RM-170, verdict, and the reflection reason
from RM-171, plus per-audit `skip`/`cached`/`scoped` resolution), a `--json` flag on
`codereview`/`pr-review`, and `--severity` filtering. `--resume` for an interrupted fan-out
follows from the same record. Skip the browser viewer OCR ships — the value is the record
and the flag, not an interface. The `.octopus/cache/` gitignore guard is the precedent for
placement.

`review-log-capture.sh` should then **consume that record** rather than grep a transcript,
which removes the truncation and the format coupling from RM-093 as a side effect.

- **Token cost:** ~0 (serialisation of data the run already produced).
- **Runtime:** ~0.
- **External deps:** none.

**Benefits:**

- **An interrupted review stops being a total loss.** A large fan-out that dies partway
  through today discards every completed sub-agent's work — the user pays the full cost
  again. `--resume` recovers it.
- **Review output becomes queryable.** `--json` + `--severity` is what lets anything
  downstream consume findings: a CI gate (RM-177), the RM-175 scorer, or a trend view
  alongside `code-metrics`.
- **Trends, not snapshots.** With runs on disk, "are the same findings recurring across
  PRs?" becomes answerable — which is where a manager learns what to teach, versus what to
  fix once.
- **Best cost-to-value ratio in the cluster.** Roughly zero token and runtime cost, and
  three other items are gated on it.

**Rationale:** Prerequisite for anything that consumes review output — the RM-175 scorer,
CI gating in RM-177, and trend tracking alongside `code-metrics` — none of which can read
a report that was never written down.

### RM-177 — Headless review in CI

- **Priority:** 🟡 Medium
- **Effort:** high
- **Status:** proposed
- **Added:** 2026-08-03

Octopus review requires a human driving an interactive agent. `.github/workflows/` carries
only `build-release.yml` and `pages.yml`. OCR runs headless in GitHub Actions, GitLab CI,
Gerrit and GitFlic, with OpenTelemetry for observability — review happens whether or not
anyone remembers to ask for it.

Ship a reusable GitHub Action that runs the review pipeline against a PR diff, posts the
aggregated report as a PR comment (already the `pr-review` Phase 5 format, signature
included), and optionally fails the check on BLOCKING/CRITICAL. Requires RM-176 for the
machine-readable output the step gates on. Given the fleet framing (`audit-fleet`,
`fleet-bootstrap`), the Action should be consumable per-repo from one pinned source, the
same delivery model the release Action already uses.

- **Token cost:** high and recurring — one full review per PR, unattended. On a 6-repo
  fleet this is the single largest ongoing spend in the cluster; RM-172 and RM-174 should
  land first to lower the unit cost.
- **Runtime:** 3–10 min per PR.
- **External deps:** **yes** — an API key with billing attached, repo/org secrets, and
  `pull-requests: write` on the workflow token. Fork PRs need the usual
  `pull_request_target` handling and a secret-exposure review.

**Benefits:**

- **Review stops depending on discipline.** Every other item improves a review someone
  chose to run. Across 6+ repos, the reviews that matter most are the ones nobody
  remembered to run — a rushed hotfix on a Friday is exactly the diff that skips
  `/octopus:codereview`.
- **A uniform floor across the fleet.** Repos at different adoption tiers currently get
  different review quality by accident. An Action pinned from one source gives every repo
  the same baseline regardless of who is working in it.
- **Human reviewers start from a cleaner diff.** The debug statement, the missing tenant
  filter and the TODO are already flagged when the human opens the PR, so their attention
  goes to design — the part no checklist covers.
- **Consistency between local and CI.** Reusing the `pr-review` Phase 5 report format and
  signature means CI does not become a second, divergent reviewer with its own opinions.
- **Adoption becomes measurable.** With RM-176, findings per repo over time feed
  `audit-fleet` — showing where standards are actually landing rather than where they
  were configured.

**Rationale:** Everything else in the cluster improves a review someone chose to run. This
is the one that makes review unconditional — and the one with a standing bill, which is
why it is Medium and sequenced last.

### RM-178 — Full-file scan mode (no git history)

- **Priority:** 🟢 Low
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-08-03

Every `audit-*` is diff-centric: the pre-pass starts from `git diff --name-only`, so an
audit of an unfamiliar codebase with no relevant recent changes finds nothing. OCR ships
`ocr scan [--path]` for exactly this — full-file review for auditing a repo you have just
inherited. Octopus has `map-system` (structure) and `code-metrics` (health signal), but no
defect scan over existing code.

Add a `--scan <path>` mode that feeds the same audit skills a file set from a path walk
instead of a diff. Unbounded scanning is the trap, so the mode must ship with
prioritisation — highest-risk paths first (the `audit-map.sh` domains), a file budget, and
resumability via RM-176 — and report explicitly what it did not cover.

- **Token cost:** **very high** — scales with repo size, not change size; easily 10–50×
  a diff review. Only viable with a hard budget and a stated coverage report.
- **Runtime:** 10–40 min for a mid-size repo.
- **External deps:** none.

**Benefits:**

- **Covers the case where the diff tells you nothing.** Inheriting a repo, taking over a
  service, or auditing a vendor drop — the risk is entirely in code nobody is currently
  changing, which every `audit-*` is structurally blind to.
- **Completes the onboarding story.** `map-system` explains the structure and
  `code-metrics` reports health; neither says "here are the defects". A new owner
  (or a new team member) gets the third piece.
- **Produces a debt baseline.** One scan establishes the inventory; the diff-mode reviews
  then keep it from growing. Without a baseline, "is this repo getting better?" has no
  starting point.
- **Reuses everything else.** It is a different file-selection front end on the same
  skills, rules (RM-174) and reflection pass (RM-171) — so it inherits their quality
  rather than needing its own.

**Rationale:** Fits the manager-multiplier framing (Cluster 16) — inheriting a repo is
when a defect scan is worth most. Lowest priority because it is the only item here that
does not improve the reviews already being run, and the most expensive to run casually.

### Cluster 32 — Audit routing has two sources of truth

_Found on 2026-08-05, running the pre-push hook's own suggestion against
`audit-scope` after RM-171 merged. The hook said "this push touches code typically
audited by `/octopus:audit-security`"; `octopus audit-scope audit-security` on the
same range answered `skip — no security changes detected`. Both are deterministic,
both answer the same question, and they disagreed. This is the failure mode
Cluster 31 was opened to remove, one layer up: not prose pretending to be code, but
two pieces of code reading different data._

### RM-179 — One source of truth for audit path matching

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented — token parity, override append, and the hook's second stage
- **Added:** 2026-08-05

`cli/lib/audit-map.sh` (the pre-push hook and `codereview` Phase 1 routing) reads
`## Path tokens` from `skills/audit-*/templates/patterns.md`.
`cli/lib/audit-prepass.sh` (`audit-scope`, RM-172) reads `pre_pass.file_patterns`
from the same skill's `SKILL.md` frontmatter. Nothing holds the two together, and
they have drifted in both directions:

| Audit | Only in `patterns.md` | Only in the frontmatter |
|---|---|---|
| `audit-security` | `login`, `signup`, `session`, `cookie` | — |
| `audit-tenant` | `multitenant`, `tenancy`, `academy` | `org` |

`audit-money` and `audit-contracts` currently agree, which is luck rather than
structure. The RM-172 parity test (`tests/test_audit_prepass.sh` T5) does not cover
this axis: it pins the compiled pre-pass against the *prose pipeline reading the
same frontmatter*, so both sides of that comparison come from one source.

**The token drift is not the whole story, and not even the main part.** The two
readers also *combine* their two signals differently, which makes them disagree
even when the data is identical:

| | Path/file signal | Line/content signal | Combined |
|---|---|---|---|
| `audit-map.sh` (hook, routing) | `## Path tokens` | `## Content regex` | **OR** — either fires |
| `audit-prepass.sh` (`audit-scope`) | `file_patterns` | `line_patterns` | **AND** — a file is a candidate only if both hit |

That is what produced the original disagreement, and it survives reconciling the
tokens: `cli/lib/review-session.sh` matches the `session` path token, so the hook
fires, but none of its added lines match `password|secret|Bearer|Authorization|SQL|querySelector`,
so the pre-pass drops it and `audit-scope` reports `skip`. This looked at first
like a choice between combinators; it is not — see the second part of the fix
below, where the asymmetry turns out to be correct and the defect is in who
reports it.

Two further defects sit in the same file:

- **The documented override contract is not implemented.** Every `patterns.md`
  header says "Overrides append; they do not replace the defaults", but
  `_audit_map_resolve_patterns` returns the first path that exists
  (`docs/<audit>/patterns.md` → `skills/<audit>/templates/patterns.md`), so an
  override *replaces*. Verified: a `docs/audit-security/patterns.md` containing
  `keycloak` leaves `auth` and `secret` unmatched. A user adding one token silently
  loses fifteen.
- **Token matching is substring, on the whole path.** `session` matched
  `cli/lib/review-session.sh` — a review session, not a user session. This one is
  not obviously fixable by anchoring (the token *is* a delimited word there), so it
  belongs in this item as a stated limitation with an escape hatch, not as a
  promise to make matching semantic.

**Fix, in two parts.** The first shipped with this item and is pinned by tests
(`tests/test_audit_map.sh` T16–T20): the token lists were reconciled toward the
union — minus `academy`, project vocabulary that leaked into a generic template,
plus `org` — a parity assertion now compares the two files for every audit that
declares both, a roster assertion stops a new audit from escaping that comparison,
`audit-contracts` is pinned as the documented cross-stack exception, and the
override appends as its own header always claimed. Both were mutation-checked:
restoring the drift fails T16, restoring the replacing resolver fails T19.

**The second part turned out not to be a choice between combinators.** Comparing
the two content vocabularies side by side settles it: the map's are
secret-detection regexes (`\bsk-\w+`, `ghp_[A-Za-z0-9]+`, `api_key\s*=`) that must
fire regardless of the file they appear in, so **OR is correct there** — ANDing
them would kill exactly the most serious case, a key hardcoded in a file whose
path matches nothing. The pre-pass's `line_patterns` narrow an already-relevant
file down to a payload, so **AND is correct there** — that narrowing is where the
RM-172 saving comes from.

The two are not redundant, they are **sequential**: a wide net, then a fine filter.
`codereview` already composes them correctly — Phase 1 routes by the matrix,
Phase 2 runs `audit-scope` and obeys its `skip`. The only component that got it
wrong was the pre-push hook, which ran stage one and reported the candidate as a
conclusion.

Fixed by making the hook run both stages before it suggests anything, and say how
many files each audit would actually look at. Verified on the case that opened this
item: the RM-171 range now produces no suggestion, matching `audit-scope`. Guarded
by `tests/test_pre_push_hook_behavior.sh`, which runs the hook against git
fixtures rather than checking its structure.

**What that surfaced, and did not cause.** The hook now inherits the pre-pass's
narrowness, so an audit whose `line_patterns` are too tight stops being suggested.
This is visible in `audit-money`: a plain `const price = 10; // cents` in
`billing.ts` matches the path token and none of
`PERCENT[_A-Z]*\s*=|\bdecimal\b|asaas|stripe|mercadopago|webhook.*(signature|hmac)`,
so it is not suggested — but `octopus audit-scope audit-money` on the same range
already answered `skip`, and `codereview` Phase 2 already would not have dispatched
it. The blindness predates this change; the hook was masking it with noise.
Calibrating `line_patterns` against real money code is the follow-up, and it is a
different question from routing.

- **Token cost:** none — all of it is bash.
- **Runtime:** none.
- **External deps:** none.

**Benefits:**

- **A suggestion that the next command refuses to act on spends attention for
  nothing.** The hook is advisory, so the cost is not a broken build — it is the
  reader learning that the suggestions are noise, which is how an advisory signal
  dies.
- **The inverse is the real risk.** The same drift can hide an audit that should
  have fired: a path token present only in `patterns.md` means the hook suggests and
  the scope resolver skips; a pattern present only in the frontmatter means nothing
  suggests it at all. Today `org` is in exactly that position for `audit-tenant`.
- **The override is the escape hatch for the substring limitation**, so it has to
  work as documented before that limitation is acceptable to live with.
- **It closes the audit that Cluster 31 opened.** RM-172 compiled the pre-pass and
  proved the protocols with a parity test; this applies the same treatment to the
  routing map, which was left on the prose side.

**Rationale:** Small, and found by using the tooling rather than by reading it — the
divergence had shipped through four releases without anyone noticing, because
nothing compares the two files.

### RM-180 — Install and refresh the git hooks

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented — `octopus hooks`, #234; source-resolution regression fixed in #236
- **Added:** 2026-08-06

Found while checking whether RM-179's fix was live: it was not, and could not be.
`.git/hooks/pre-push` in this repo was an **inlined copy** of the hook frozen at
roughly v1.80.1 — eighteen versions and two fixed defects behind — with a dead
trailing line pointing at a `/tmp` cache directory. `octopus update` did not
refresh it. Neither did `setup`.

`deliver_git_hooks` (RM-029) had three defects that compounded into "every git
hook fix ships to nobody":

- It installed the audit hook with `cp`, so the hook froze at the version that
  installed it. The rules-sync hooks were installed as wrappers delegating to an
  absolute path, which is why only those two ever self-updated.
- It did nothing at all when the ownership marker was already present. Not "update
  if stale" — nothing. Once installed, never refreshed.
- Its chain-mode branch appended the delegation line to the end of an existing
  hook, which for its own inlined copy meant appending after that copy's `exit 0`,
  where it could never run. That is the dead line above, and appending to an
  arbitrary third-party hook is unsafe for the same reason in general.

**Fix.** `cli/lib/hooks.sh` — `octopus hooks status|install|uninstall` — writes a
three-line wrapper, owns hooks by an `# octopus:<name>` marker, is idempotent, and
reports `ok` / `stale` / `missing` / `foreign` per hook. A hook it did not write is
never touched: it prints the delegation line to add by hand, with `--force` as the
explicit opt-in. `setup` delegates to it, so `octopus update` — which re-runs
setup — now refreshes every hook it owns.

The load-bearing detail is **which path the wrapper names**: `~/.octopus-cli/current`,
the symlink `octopus update` re-points, never the versioned directory behind it. A
wrapper naming a version is the original bug. A repo carrying Octopus itself points
at its own working tree instead, so a change under test is not shadowed by a release.

- **Token cost:** none.
- **Runtime:** none.
- **External deps:** none.

**Benefits:**

- **Hook fixes reach users.** Before this, they reached `main` and stopped. RM-179's
  hook fix shipped in v1.98.1 and was running nowhere, including here.
- **Staleness becomes visible.** `octopus hooks status` answers "is what is
  installed what is shipped?", which nothing could answer before.
- **A third-party hook is safe.** The old chain mode appended blindly; the failure
  was silent in both directions — the appended line might never run, and the host
  hook might break.

**Rationale:** Found by verifying rather than assuming. RM-179 was released,
documented as implemented, and inert — the gap between "merged" and "running" had
no test and no command that could even report it.

**Follow-up (#236).** The first cut resolved the wrapper's target from where the
*code* was running rather than from the *repo* being set up, so the same repo got
different hooks depending on which entry point touched it last: `octopus hooks
install` from a working tree pointed at the tree, while `octopus update` — which
re-runs setup from the cache — pointed at the release. This repo ended up with two
hooks on the release and one on the working tree, which is the mixed state the
command exists to prevent. Resolution now reads the target repo's toplevel, and
covers both supported layouts (the Octopus repo itself, and Octopus vendored at
`<toplevel>/octopus`). Pinned by an assertion that both entry points agree.

### RM-181 — Human verdicts on review findings, and a precision score

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** implemented — `review-session judge|score`, #235
- **Added:** 2026-08-06

RM-175 is the item that makes every quality claim in Cluster 31 falsifiable, and
its cost of entry is an annotated corpus: 15–25h of human judgement that cannot be
generated by the system under test. That price has kept it proposed while four
items shipped on top of unmeasured assumptions — including RM-171, whose CHANGELOG
entry says outright that its calibration is unprovable.

This is the first tier of RM-175, and it costs no annotation project. Since RM-176
every review already persists its findings with origin, severity and anchor; since
RM-171 it also persists what the reflection pass dropped and why. The only missing
piece was a place to put the human's answer. `review-session judge` records one
verdict per finding, `review-session score` aggregates across every record.

The verdict vocabulary carries the design decision that keeps the number honest:

| Verdict | Counts as | Why |
|---|---|---|
| `real` | hit | acted on |
| `wont-fix` | **hit** | a real finding you chose not to act on is still a true positive; scoring it as a miss is the standard way to make a reviewer look worse than it is |
| `false` | miss | the only precision failure |
| `wrong-location` | neither | an anchor failure (RM-170), not a judgement failure — it leaves the denominator rather than polluting it |

Verdicts live in a sidecar TSV beside the record, not inside it: the record is
written without jq so one is still produced in degraded environments, and
rewriting that JSON to add a field would put jq on the write path. Append-only
keeps writes a `printf`; the score folds to last-wins, so correcting a verdict
does not double-count.

Filtered findings are judgeable too, which is the part that pays for itself
immediately: of what the reflection pass dropped, how much was actually real. That
is the one direction of RM-171's calibration measurable without a corpus at all.

- **Token cost:** none — all of it is bash and jq on read paths.
- **Runtime:** none.
- **External deps:** none.

**Benefits:**

- **Ends prompt tuning by opinion, incrementally.** The full harness is still worth
  building; this makes the first number available now, from reviews that were going
  to happen anyway.
- **Measures the filter that is already shipping.** RM-171 blocks and drops findings
  today with no evidence either way. `filtered_wrong` is that evidence.
- **The corpus accumulates as a byproduct.** No annotation sprint, no CI, no API
  budget — the cost is one verdict per finding a human was already reading.

**What it does not give: recall.** The record only contains findings the reviewer
emitted, so it can never report what was missed. Recall needs either RM-175's
annotated corpus or a history-mined one (blame back from bugfix commits to the diff
that introduced the defect) — a separate item, and the honest limit of this one.

**Rationale:** RM-175's value was never in dispute, only its entry cost. Splitting
off the half that needs no annotation turns "unfalsifiable" into "partially
measured" for the price of a subcommand.

### Cluster 33 — Draft PR support

_Found on 2026-08-07. `pr-open` only ever opened ready-for-review PRs, so
opening work-in-progress for CI feedback or an early architectural read meant
dropping out of Octopus and running `gh pr create --draft` by hand — which
forfeits the agent-written title and body that is the point of the command._

### RM-182 — `pr-open --draft` and a `pr-ready` command

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented
- **Added:** 2026-08-07

`--draft` on `cli/lib/pr-open.sh` passes through to `gh pr create`, with the
agent forwarding it from `$ARGUMENTS`; the CLI reports it back as
`OCTOPUS_PR_DRAFT=true`. Promotion is a first-class command rather than a side
effect of `pr-review`: `octopus pr-ready [<n>]` reads `isDraft`, exits 0 when
the PR is already ready, and otherwise runs `gh pr ready`. `dev-flow` gains a
matching `ready` action.

Draft is opt-in per invocation — no `.octopus.yml` default and no heuristic
auto-draft from `wip/` branches or failing tests. Opening a PR is an
outward-facing act; guessing its state is worse than being told.

Spec: `docs/specs/pr-draft-support.md`.

### Cluster 34 — Cross-environment hook drift

_Found on 2026-08-21. A user hit Claude Code hook errors after installing
Octopus from WSL and then opening the same project with the native Windows
build of Claude Code. `deliver_hooks` writes absolute POSIX paths into
`.claude/settings.json`, tied to whichever shell ran `octopus setup` — a
Windows-side shell can't resolve them, and the failure happens before any
Octopus bash code runs, so no hook can self-report it. Auditing the rest of
the delivery layer for the same bug class turned up a second, already-present
instance: `cli/lib/hooks.sh` bakes the identical kind of absolute path into
the git hooks it installs (`post-checkout`/`post-merge`/`pre-push`)._

_Second axis found on 2026-09-08. Same function, different variable:
`deliver_hooks` pins not only the host but the **version**, writing
`~/.octopus-cli/cache/vX.Y.Z/hooks/...`. A user's project was left on
`v1.100.0` paths after that cache directory was gone; all ten Claude Code
hooks — four `PreToolUse`, six `Stop` — failed `not found` on every tool call.
They are non-blocking, so nothing stopped: a full `architect` + `security`
review of a PR ran to completion with `detect-secrets`, `destructive-guard`,
`grounding-check` and `verification-check` silently absent. Why the directory
disappeared is unexplained — nothing in `install.sh` prunes old versions, and
only `--uninstall` (which wipes the whole cache) or manual removal deletes
one — but the pinning is what turns any such disappearance into a
project-wide outage._

### RM-183 — Warn on host-environment drift when regenerating hooks

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** implemented
- **Added:** 2026-08-21

Simultaneous cross-platform support was ruled out: whichever binary executes a
hook command decides how it's interpreted (bash with a shebang vs. `cmd.exe`
for Claude Code hooks; the same split for git's own hook invocation), and
that's fixed by the host running it, not by anything Octopus writes into the
path. A hook that tries to warn about this at runtime — e.g. `session-start`,
or the git hook itself — fails for the exact same reason as the hooks it
would be warning about, at the same time, so nothing is left running to say
so.

The only point where the check is reliably executable is `octopus setup` /
`octopus hooks install` itself, which always runs in a working shell. A new
`_octopus_host_env()` helper (`cli/lib/ui.sh`) coarsely classifies the
current shell (`wsl`, `msys`/Git Bash, `cygwin`, `macos`, `linux`). Two
call sites bake an absolute POSIX path into a command another binary later
execs, and both now record `_octopus_host_env()` to the same per-repo marker
(`.octopus/setup-env`, gitignored) right after writing: `deliver_hooks()`
(`setup.sh`) for Claude Code's `.claude/settings.json`, and
`_hooks_check_env_drift()` (`cli/lib/hooks.sh`, called from `install`) for the
git hooks `_hooks_wrapper()` installs. If a prior marker exists and disagrees
with the current run, either one prints a `WARNING:` line naming both
environments and pointing at the fix (re-run setup/hooks install from the
other side too). Writing the marker in the same call that compares it makes
repeated or multi-agent runs self-quieting — only the first mismatch in a run
warns.

Rules/skills/commands/mcp delivery were checked and ruled out as the same bug
class: they either write no absolute executable path (mcp, commands) or fail
a structurally different way (rules/skills symlinks) that this marker isn't
built to catch.

This doesn't make switching seamless — it makes the switch legible instead of
a cryptic hook failure on the side that went stale.

### RM-188 — Point delivered hook paths at `current`, not at a version

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** implemented
- **Added:** 2026-09-08

`deliver_hooks` (`setup.sh`) rewrote each relative `octopus/hooks/...` command
into an absolute path rooted at the *versioned* cache entry. The comment above
the prune block already conceded the consequence — "its command path is
version-pinned, so it goes stale on every update" — and the compensation was
that every `octopus setup` drops the previous Octopus hooks by prefix and
re-adds the current set. That only fires in repos where `setup` is re-run;
every other repo keeps naming a release the cache may no longer hold.

**This was never a new idea.** The other half of the same delivery layer had
already made the call, with the rationale written down at
`cli/lib/hooks.sh:57`: the git hooks name the cached release "through the
`current` symlink, never through the versioned directory it resolves to, so
`octopus update` moves every installed hook at once". `octopus setup` even
prints it — *"Hooks point at ~/.octopus-cli/current — 'octopus update' moves
them with it."* Git hooks moved with the CLI; Claude Code hooks did not. The
work was making the two halves agree, and `_resolve_hook_root` deliberately
mirrors `_hooks_source_root`'s shape: a tree that is not a cache entry keeps
its own path, everything else goes through the link.

**The prerequisite, and the reason this was not a one-line change.** `current`
was only repointed by `install.sh` (`update_symlink`). The shim's own
`install_release` (`bin/octopus`) called `write_metadata` in all three branches
and repointed `current` in none — bootstrap and dev-checkout both left it
behind. Redirecting hooks through `current` before fixing that would trade a
loud failure (`not found`, every hook, impossible to miss) for a silent one
(hooks executing an *older* release's code with no signal), which is strictly
worse. A new `update_current` now runs in every successful branch and warns if
the link cannot be established.

**What shipped:**

- `bin/octopus` — `update_current()`, called from all three `install_release`
  branches. `command_update` already installs before re-running setup, so the
  link is correct by the time hooks are written.
- `setup.sh` — `_resolve_hook_root()` writes through `current`, but only when
  the install root is a cache entry that `current` actually resolves to. The
  case the guard carries is a **lockfile-pinned repo**: `install_root` is
  `cache/<pinned>` while `current` names a different release, so borrowing the
  link would deliver another tree's hooks. An install root outside the cache
  (`bash setup.sh` from a working tree) keeps its path for the same reason.
  A dev checkout registered through `octopus install` does *not* keep the
  literal path — it is cached as `cache/<version> -> <tree>`, both sides of the
  realpath comparison resolve to that tree, and the hooks go through `current`,
  reaching the tree in two hops.
- `setup.sh` — the prune now owns two prefixes, the delivery root *and* the CLI
  cache root. Ids carry the prune for hooks still in the template; a hook
  **retired** between versions has no incoming id, and under the new scheme its
  path is `<root>/current/...`, which the install root's parent (`<root>/cache`)
  does not cover. Without the second prefix, retired hooks would accumulate
  forever — caught by mutation testing, not by the first round of tests.
- `bin/octopus` — `_doctor_current_link()`. The original write-up claimed
  `_doctor_broken_symlinks` already covered the new single point of failure;
  it does not. That check walks `<root>/cache/*` and `current` lives at
  `<root>/current`, so the link had no coverage at all. It now reports missing,
  dangling, and pointing-at-another-release. It compares resolved paths rather
  than the link's basename, because a dev checkout is cached as
  `cache/<version> -> <working tree>` and a name comparison would flag every
  developer's install.

**Verified end-to-end**, not only by unit tests: a real `octopus setup` driven
through the shim against a fixture cache writes `<root>/current/hooks/...` and
those paths resolve. Both production changes are mutation-checked — reverting
`update_current`, `_resolve_hook_root`, the second prune prefix, or the doctor
call each turns tests red.

**What is given up.** A repo can no longer sit on an older Octopus while the
CLI moves on. That was nominal rather than real: `octopus setup` already
rewrote the paths to whatever version invoked it, so the pin survived only
until the next setup in that repo, and it was never exposed as a supported
option.

**A third defect the gate surfaced, also fixed here:** the download branch of
`install_release` removed `$target` *before* invoking the installer. When
`current` already named that version the link dangled for the whole network
fetch — and permanently if the fetch failed, which is exactly the outage this
item exists to prevent, reintroduced by the installer itself. The removal was
redundant besides: `install.sh` clears the destination in `download_release`,
after the download and immediately before the `mv`. Dropping it makes a failed
install a no-op instead of a broken one. The one remaining window is `ln
-sfn`'s internal unlink-and-symlink, which is sub-millisecond and has no
portable atomic replacement (`mv -T` is GNU-only).

**Not addressed here.** Why the `v1.100.0` cache entry vanished in the first
place is still unknown — nothing prunes old versions, and only `--uninstall`
(which wipes the whole cache) or manual removal deletes one. This change makes
the disappearance survivable rather than explained.

**Caught by the architect gate, and fixed before merge:** `update_current`
shipped with unreachable error handling. `rm -f` on the link ran unguarded
under `set -euo pipefail`, so a `current` that is a directory rather than a
symlink — which is what `install.ps1`'s Windows junction looks like from Git
Bash — aborted `install_release` before `write_metadata`, with the warning the
function already carried never firing. Reproduced: `EXIT=1`, no metadata, a raw
`rm` error. `rm -rf` is not the alternative — MSYS2 recurses *through* a
junction and would delete the release tree it names. The fix drops the separate
removal for `ln -sfn`, which replaces a symlink instead of writing through it,
returns early with an actionable warning when the link is not a symlink, and
checks success with `readlink` against the target rather than `-e` (an
existence test is satisfied by a link still naming the previous release — the
silent wrong-version state the function exists to prevent).

**Also caught by review, and fixed before merge:** widening the delivered path made
`_doctor_stale_hooks` blind to it — its pattern was scoped to
`.octopus-cli/cache/`, so the check that diagnosed this very outage would have
silently stopped seeing the paths it exists for. It now matches `.octopus-cli/`
and asks a question with no version in it. A second one: the new link check
first took its version from `resolve_version()`, which is lockfile-first and
therefore project-scoped, and would have reported the global link as wrong in
every repo pinned through `.octopus/cli-lock.yaml`. It reads `metadata.json`
instead — global question, global answer.

### RM-189 — One hook-root resolution for both halves of the delivery layer

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-09-08

RM-188 left `deliver_hooks` and `octopus hooks install` answering "where do
hooks point" with two different rules. `_hooks_source_root` (`cli/lib/hooks.sh`)
decides from the **target repo** — RM-180 fixed it there precisely so the answer
stops depending on which entry point ran, with `tests/test_hooks_install.sh`
asserting both entry points agree. `_resolve_hook_root` (`setup.sh`) decides
from the tree it is running in, which is the shape RM-180 rejected: `octopus
setup` from a dev checkout writes the working tree into `settings.json`, while
`octopus update` re-running the same setup writes `current`. Git hooks stay on
the working tree either way, so a hook change under test is exercised by one
half and shadowed by the other — the disagreement RM-188 set out to end,
displaced onto a different axis rather than removed.

Two reviewers disagreed on this during RM-188, and one side's premise turned
out to be false — recorded here so whoever picks this up does not re-argue it.
The claim was that the running-tree guard is load-bearing because `current`
resolves to a developer's own checkout once they `octopus install` it, so
without the guard their hooks would swing away from the tree they are editing.
The architect gate reproduced the opposite: through the shim, that developer's
hooks are *already* delivered through `current`, because both sides of the
realpath comparison resolve to the same tree. The guard's real case is the
lockfile-pinned repo. So the objection to adopting the target-repo rule is
weaker than it looked, and the two halves disagreeing remains the live cost.

The shape if adopted: one `octopus_hook_root()` in `cli/lib/ui.sh` — already
sourced by both `setup.sh` and `cli/lib/hooks.sh`, and already the home of
`_octopus_host_env()`, put there by RM-183 for this same pair of call sites.
Computing it in bash lets the Python heredoc take a single `hook_root`
argument and drop both the cache-root argument and its conditionals.

**Second half of the same item, raised by the architect gate on RM-188's PR:**
`current` is now read through three different predicates at four sites —
`-L` in `_resolve_release_root` (`bin/octopus`) and `_hooks_source_root`
(`cli/lib/hooks.sh`), `-e` in `_doctor_current_link` (`bin/octopus`), and a
write in `update_current`. A Windows junction is invisible to the first two
and visible to the others, so one object answers "does this link exist and is
it usable" three ways. RM-188 is what promotes `current` from a convenience
into the anchor every delivered hook resolves through, which is what makes the
divergence matter — and a single accessor would have surfaced RM-188's
blocking defect (an unguarded `rm -f` on a junction) at design time rather
than in review. Folded in here rather than filed separately: the same edit
that settles hook-root resolution should settle how the link is read.

### RM-190 — One name for the CLI cache root

- **Priority:** 🟢 Low
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-09-08

The same directory is read through three different environment variables:
`OCTOPUS_CLI_CACHE_ROOT` (`bin/octopus`), `OCTOPUS_CACHE_ROOT`
(`cli/lib/hooks.sh`), and `OCTOPUS_CACHE_DIR` (`install.sh`, mirrored in
`install.ps1`). All default to `$HOME/.octopus-cli`, so nothing is broken until
someone overrides one — and RM-188 made that divergence load-bearing, because
Claude Code hooks now resolve under the first name while git hooks resolve
under the second. Observed directly while testing RM-188: a fixture cache root
exported under one name sent the two hook families to two different trees, with
nothing reporting it. The test suite already carries the split —
`tests/test_hooks_injection.sh` exports one name and `tests/test_hooks_install.sh`
the other to relocate the identical directory.

`install.sh` and `install.ps1` are fetched and run standalone, so they cannot
source anything and keep their own definition; the fix is to settle the two
in-tree readers on one name, with the old one honoured as a fallback.

### RM-191 — Mark Octopus-owned hooks instead of inferring ownership from paths

- **Priority:** 🟢 Low
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-09-08

`deliver_hooks` decides which hooks in `settings.json` are Octopus's to replace
by matching command-path prefixes. `cli/lib/hooks.sh` solved the same problem
for git hooks with an explicit marker — *"a hook carrying `# octopus:<name>` is
ours to rewrite"* — which is why that half needed no change when the path
scheme moved and this half needed two: RM-188 had to add a second prefix, found
by mutation testing rather than by the first round of tests.

The path rule is also over-broad in one direction: for a dev checkout at
`~/Projects/octopus` the owned prefix becomes `~/Projects/`, so a user-added
hook whose script lives anywhere under that tree is pruned as Octopus-owned.
Every template hook already carries an `id`; the only thing ids miss is a hook
**retired** between versions, which a delivered-id list under `.octopus/`
(beside the existing `setup-env` and `cli-lock.yaml`) closes exactly and
path-independently.

### Cluster 35 — Extensibility axis (the other half of the design ruler)

_Proposed (added 2026-08-29). Seeds from
[research](research/2026-08-29-extensibility-axis.md). `audit-style` owns one
half of a design ruler (`over-engineering`: premature abstraction, speculative
hierarchy, DRY-before-three) and nothing owns the other: code so rigid that
every extension costs a multi-file edit. The half was missing because the
**evidence** was missing — judging rigidity by taste collides head-on with the
repo's anti-over-engineering posture. The interview reframed the trigger as
**rigidity under change**, not absence of a pattern, and resolved the governing
constraint: it must run where the `quality` bundle, `lizard`/`madge` and CI are
all absent, which rules out reusing `hotspots` (needs `lizard`) and any static
import graph. Co-change beat static fan-out because `git log` alone answers it
and because it proves the coupling repeatedly **cost** something. The unified
ruler: abstraction without co-change is premature abstraction; co-change
without abstraction is rigidity — one measurement, two opposite verdicts. Half
the capability already exists (RM-149's `cm_git_churn`, whose nominal per-file
data is computed and then discarded). Decision recorded in
[ADR-012](adr/012-rigidity-evidence-measure-vs-gate.md). Build order: RM-184;
RM-185 is independent._

| RM | Item | Theme |
|----|------|-------|
| RM-184 | Extensibility axis — `git-signals` + `rigidity` finding + architect classification | measure vs. gate |
| RM-185 | Extract the layered-config resolver shared by `kr_*`, `cm_*` and `gs_*` | follow-up / DRY |

### RM-184 — Extensibility axis: `git-signals`, the `rigidity` finding, architect classification

- **Priority:** 🔴 High
- **Effort:** medium
- **Status:** implemented
- **Added:** 2026-08-29
- **Research:** [extensibility-axis](research/2026-08-29-extensibility-axis.md)
- **ADR:** [ADR-012](adr/012-rigidity-evidence-measure-vs-gate.md)

Four moving parts. A new `cli/lib/git-signals.sh`, dispatched as
`octopus git-signals`, computes per-path churn and co-change clusters — git
only, stack-agnostic, ~0 LLM tokens. `cm_git_churn` moves there and
`code-metrics` consumes it, leaving `hotspots` unchanged. `audit-style` gains a
third finding type, `rigidity`, carrying cluster members, co-change count, and
whether the diff *adds* a member; it stays signal-only. `architect` classifies:
`ADVISORY` by default, `BLOCKING` only when the diff enlarges the cluster —
symmetric with how premature abstraction is already charged. `mentor` names the
principle (SOLID) and the pattern (GoF), always bound to the evidence.

**Rationale:** Closes the only half of the design ruler nobody owned, and
hardens the half that existed by moving it from taste to measurement.
Maintainability outranks YAGNI here, but only where a measurement says so.

**Open questions for the spec:** thresholds (window, minimum co-change count,
minimum cluster size); ranking and a per-PR finding ceiling, since noise is the
dominant failure risk; whether naming escalates above Haiku, or is left to
`architect` on the frontier tier that already adjudicates audit findings
(RM-130); explicit degradation — a shallow clone must report *unavailable*,
never `0`; and the **finding shape**, because a `rigidity` finding names a
cluster while `review-anchor` (`pr-review` Phase 4.5) verifies a single
`path:line`. The working assumption is to anchor on the diff file that enlarges
the cluster and carry the rest as evidence, or the finding is demoted to
QUESTION/`unanchored` before it is ever posted.

_**Cluster 35 partially implemented.** RM-184 landed via #240 (merged
2026-08-30). Decisions resolved in build: cohesion is **Jaccard**, not
`support / min(a,b)` — the first implementation used `min()` and a fixture
caught it scoring a changelog 1.0 against every partner, which would have
dragged a whole repo into one cluster; `enlarges` is defined mechanically
(touches >=2 members AND adds >=1 outsider) so the gate never rests on
judgment; `max_findings` defaults to 1, which is where the "findings about THIS
change" criterion is enforced; and `unavailable` prints no cluster line at all,
so absence of evidence can never be read as a clean bill of health. Config
reuses the `code_metrics` layered resolver via a new `CM_CONFIG_ROOT`
indirection rather than a third copy. Suite: `test_git_signals` 35/0,
`test_code_metrics` unchanged at 106/0 (the regression net for the
`cm_git_churn` move). `test_context_budget` keeps its three pre-existing
failures from main, with a +2 token delta. RM-185 remains open._

### RM-185 — Extract the layered-config resolver

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-08-29
- **Research:** [extensibility-axis](research/2026-08-29-extensibility-axis.md)

`kr_override`/`kr_field` (`cli/lib/knowledge-root.sh:79-109`) and
`cm_override`/`cm_field` (`cli/lib/code-metrics-lib.sh:125-137`) are two
parallel implementations of the same layered `.octopus.yml` read. RM-184 makes
it three. Extract a shared resolver, carrying over `cm_field`'s numeric guard —
the security boundary that stops attacker-influenceable config from being read
as awk program text (closed in the #175 review).

**Rationale:** The third occurrence is exactly the threshold
`rules/common/coding-style.md:9` sets for extraction — the same ruler RM-184
builds, applied to Octopus itself. Deliberately kept out of RM-184's scope so
the axis does not carry a refactor it does not need.

### Cluster 36 — Release publishing gaps

_Found on 2026-08-31, both during and immediately after the v1.102.0 release.
A user installing on a second machine hit `Failed to download v1.102.0`
(`install.sh:375`) while the release itself was intact — five assets, workflow
green. The cause was ordering, not packaging: `gh release create` publishes
instantly, `build-release.yml` fired on `release: published` and needed ~18s
plus runner queue time to attach the tarball, and anything resolving `latest`
in that window found a version whose tarball did not exist yet. Every release
had this window; it just needed someone installing during it. The obvious fix —
create a draft and promote it — does not work: GitHub fires no workflow for
draft-release activity, and un-drafting fires `published`, landing in the same
window. The second, smaller defect surfaced in the same release: the GitHub
Release had an empty name, because `create-gh-release` never passed `--title`._

| RM | Item | Theme |
|----|------|-------|
| RM-186 | Release assets must exist before the release is visible | fix / delivery |
| RM-187 | GitHub Releases ship with an empty name | fix / polish |

### RM-186 — Release assets must exist before the release is visible

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-08-31

Move `build-release.yml` from `release: published` to `push: tags: v*`, so the
build starts at the tag push rather than at the release. `create-gh-release`
creates the release as a **draft**; the workflow waits for that draft to exist
(60 × 5s — the tag push and the release creation are separate steps on the
maintainer's machine), attaches the assets, and only then runs
`gh release edit --draft=false`.

**Rationale:** The release becomes visible only once it is installable. A
failed build now leaves an invisible draft instead of a published release that
404s — the failure mode moves from the user's machine to the maintainer's
dashboard.

### RM-187 — GitHub Releases ship with an empty name

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-08-31

`create-gh-release` called `gh release create` without `--title`, so the release
name was empty and GitHub fell back to displaying the raw tag. Every release up
to v1.102.0 is nameless. The title now defaults to the version, with an
optional third argument appending a short human theme
(`v1.102.0 — The rigidity axis`).

### Cluster 38 — Anthropic reference-repo parity

_Added 2026-11-29. Gap analysis against five public Anthropic repositories
(`claude-code-playground`, `skills`, `claude-plugins-official`,
`launch-your-agent`, `knowledge-work-plugins`) — see
[research](research/2026-11-29-anthropic-reference-repos.md). The engineering
workflow core is already covered; the gaps are distribution, a handful of
engineering-leadership skills, and capabilities the ecosystem now ships that
Octopus should recommend rather than rebuild. RM-196..199 are the exception by
decision: they are built natively, as an `octopus <cmd>` core plus a thin
skill, so they work in every assistant Octopus delivers to — a Claude Code
plugin would cover only one._

| RM | Item | Theme |
|----|------|-------|
| RM-194 | Recommend the official LSP plugins from the `stack-*` bundles | ecosystem / stack |
| RM-195 | Ship Octopus as a Claude Code plugin marketplace | distribution |
| RM-196 | `incident-response` skill | manager multiplier |
| RM-197 | `standup` skill | manager multiplier |
| RM-198 | Personal impact report from session transcripts | manager multiplier |
| RM-199 | Publishable living status page | knowledge output |
| RM-200 | Recommend Anthropic's document and MCP skills | ecosystem |
| RM-201 | Interview → Managed Agent → scheduled deployment | agents |
| RM-202 | Author hooks from natural-language intent | hooks |
| RM-203 | Behavioral-equivalence proof for migrations | refactoring |
| RM-204 | Evaluate the low-stakes leftovers | triage |

### RM-194 — Recommend the official LSP plugins from the `stack-*` bundles

- **Priority:** 🔴 High
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

LSP is parked under Cluster 15 (Tier B) as "high value, high effort — probably
needs an MCP server wrapping language servers per stack". The official
marketplace now ships `typescript-lsp`, `csharp-lsp` and `pyright-lsp`, which
are exactly the stacks `stack-typescript`, `stack-csharp` and `stack-python`
cover. Have each bundle recommend (or, with consent, enable) the matching
plugin during `octopus setup`, and have `octopus doctor` report when the
language server binary it depends on is missing.

**Rationale:** The premise that kept LSP parked no longer holds. Symbol
navigation is the practice the large-codebase article called critical for typed
languages, and it now costs a manifest entry instead of an MCP server.

---

### RM-195 — Ship Octopus as a Claude Code plugin marketplace

- **Priority:** 🔴 High
- **Effort:** high
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

Publish a `.claude-plugin/marketplace.json` so Octopus bundles install via
`/plugin marketplace add` + `/plugin install`, alongside the existing submodule
and `setup.sh` path. Open questions for the spec: which artifacts a plugin can
carry versus what still needs `setup.sh` (rules, `.octopus.yml`, generated
`CLAUDE.md`, multi-assistant delivery); whether each bundle is its own plugin;
and how plugin versioning lines up with Octopus releases and signing (RM-152..155).

**Rationale:** Every Anthropic repo in the reference set is plugin-installable;
Octopus is not. For a team rolling Octopus across many repos, the submodule is
the highest-friction step, and Claude Code users already expect the plugin
path.

---

### RM-196 — `incident-response` skill

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** in progress
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)
- **Spec:** [incident-response](specs/incident-response.md)

A skill for the tech-lead bundle, on an `octopus incident` record core
(ids, UTC timestamps, status and an append-only timeline written by the tool,
not the model), that runs the incident loop: timeline capture,
impact and blast radius, mitigation log, then a blameless postmortem whose
action items land in the roadmap and whose non-obvious causes feed `knowledge/`
(reusing the `debug` protocol's "document the non-obvious cause" step).
Reference: `knowledge-work-plugins/engineering/skills/incident-response`.

**Rationale:** Incidents are where a team learns the most and records the
least. Cluster 16 already names "an engineer who just debugged a production
incident" as the payoff case for the knowledge loop, but no skill exists to
drive it.

---

### RM-197 — `standup` skill

- **Priority:** 🟡 Medium
- **Effort:** low
- **Status:** in progress
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)
- **Spec:** [standup](specs/standup.md)

Produce a standup digest — done, in progress, blocked — from git activity, open
PRs and review state, and roadmap status since the last run, per person or per
team. Read-only and grounded, with the same watermark approach as
`knowledge-briefing`; cadence is left to `/schedule` or `/loop`. Core:
`octopus standup`, so every assistant gets the same digest. Reference:
`knowledge-work-plugins/engineering/skills/standup`.

**Rationale:** A manager across several repos spends standup time
reconstructing state the tools already have. This is cheap given the
`knowledge-briefing` machinery, and fits the tech-lead bundle.

---

### RM-198 — Personal impact report from session transcripts

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** in progress
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)
- **Spec:** [impact-report](specs/impact-report.md)

`octopus impact` reports what was shipped over a window — commits, lines,
assistant co-authorship (from `Co-Authored-By` trailers), PRs opened and
merged, reviews given — from git and gh, which every assistant leaves behind.
Session activity per project comes from local transcripts where an adapter
exists (Claude Code and Codex), reading metadata only; Gemini, Copilot and
OpenCode are reported `unavailable:no-adapter`, never zero. Markdown and HTML
reports land in user config, never a repo. Reference, not dependency: the
`receipts` plugin, which reads Claude Code transcripts only.

**Rationale:** The question "what is all this actually getting us?" comes up
when rolling Octopus out to a team. A grounded answer from real data beats
anecdotes, and it doubles as input for performance reviews and retros.

---

### RM-199 — Publishable living status page

- **Priority:** 🟡 Medium
- **Effort:** medium
- **Status:** in progress
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)
- **Spec:** [status-page](specs/status-page.md)

`octopus status-page` renders a consigliere project or context `state.md` — or
`docs/roadmap.md` — into one self-contained HTML file (no scripts, no external
assets, light/dark), regenerated in place with a summary of what changed.
Blockers and actions lead; Political risk is opt-in; state pages are written
only inside the workspace (write-guard). A separate skill keeps
`context-status` read-only. Reference, not dependency: `project-artifact`,
which needs Claude Code's Artifact tool and a claude.ai login.

**Rationale:** Today both skills answer in text that lives only in the
terminal. A transversal project (Cluster 17) needs something stakeholders can
open without an assistant session — in any assistant.

---

### RM-200 — Recommend Anthropic's document and MCP skills

- **Priority:** 🟡 Medium
- **Effort:** trivial
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

Point to `anthropics/skills` from the relevant bundles instead of building
equivalents: `docx` / `pptx` / `xlsx` / `pdf` from `docs` and `consigliere`
(which today only *read* PDFs via `digest-source`), and `mcp-builder` from the
bundles that ship `mcp/` templates. Document it in the bundle descriptions and
the site.

**Rationale:** These are maintained upstream and already well made. Rebuilding
them would add maintenance without adding value; recommending them closes the
"cannot produce Office files" gap at no cost.

---

### RM-201 — Interview → Managed Agent → scheduled deployment

- **Priority:** 🟢 Low
- **Effort:** high
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

A flow that takes an `interview` output, scopes a v0 agent, launches it on
Claude Managed Agents, grades runs against the interview's definition of done,
and optionally puts it on a scheduled deployment. Reference:
`anthropics/launch-your-agent` (an unmaintained reference implementation).

**Rationale:** Worth having only if teams start building their own agents.
Octopus already owns the interview and the definition of done, so the missing
part is the launch-and-grade loop. Low priority until there is demand.

---

### RM-202 — Author hooks from natural-language intent

- **Priority:** 🟢 Low
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

Let a team describe a rule ("warn when someone edits a migration that has
already shipped") and get a project-local hook in the shape of the Octopus
hooks, with an opt-out and a test, instead of hand-editing `hooks.json`.
Reference: the `hookify` plugin.

**Rationale:** Octopus ships a fixed set of hooks plus per-hook opt-out. Teams
with repo-specific guardrails have no guided way to add their own, so those
guardrails end up as CLAUDE.md prose that never fires.

---

### RM-203 — Behavioral-equivalence proof for migrations

- **Priority:** 🟢 Low
- **Effort:** medium
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

When `refactor-deepen` (or a framework or version migration) changes structure,
generate characterization tests against the old code first and require them to
pass against the new code. Reference: the `code-modernization` plugin.

**Rationale:** "Behaves like the old code" is the claim every migration makes
and few prove. It fits the existing TDD and verification discipline and makes
large refactors reviewable.

---

### RM-204 — Evaluate the low-stakes leftovers

- **Priority:** 🟢 Low
- **Effort:** low
- **Status:** proposed
- **Added:** 2026-11-29
- **Research:** [anthropic-reference-repos](research/2026-11-29-anthropic-reference-repos.md)

Decide, for each, whether to recommend it, absorb it, or reject it: the
`ralph-loop` plugin (overlaps the native `/loop` and the `octopus control`
runner), the playground's UI mods (`token-weather` overlaps `context-budget`;
`blast-radius` may complement the review engine), and the `brand-guidelines` /
`theme-factory` skills (relevant to the `growth` bundle's launch kits).

**Rationale:** None of these justifies its own item yet, but leaving them
unexamined means re-running this analysis later. One triage pass settles them.

---
