# Research: anthropic-reference-repos

**Date:** 2026-11-29
**Trigger:** External reference — a circulated list of five public Anthropic
repositories presented as "the setups the Anthropic team works with". Gap
analysis: what do they offer that Octopus does not?

## Context

The five repositories, inspected directly (README + tree) rather than from the
post's descriptions, which were partly inaccurate:

| Repo | What it actually is |
|------|---------------------|
| [`claude-code-playground`](https://github.com/anthropics/claude-code-playground) | DevRel playground, explicitly "not best-practice canon". `hooks/`, `claude-md/`, `settings/`, `workflows/` currently hold only a README; the real content is three UI mods (`blast-radius`, `replay-theater`, `token-weather`). |
| [`skills`](https://github.com/anthropics/skills) | Agent Skills spec + examples: `docx`, `pdf`, `pptx`, `xlsx`, `mcp-builder`, `skill-creator`, `webapp-testing`, `doc-coauthoring`, `brand-guidelines`, `theme-factory`, … Installable as a plugin. |
| [`claude-plugins-official`](https://github.com/anthropics/claude-plugins-official) | The official plugin marketplace. ~40 first-party plugins (LSP per language, `code-review`, `hookify`, `ralph-loop`, `receipts`, `project-artifact`, `code-modernization`, `claude-code-setup`, …) plus `external_plugins/` (telegram, discord, imessage, linear, playwright, …). |
| [`launch-your-agent`](https://github.com/anthropics/launch-your-agent) | Two skills that take a founder from interview → scoped v0 → live **Claude Managed Agent** → graded run → scheduled deployment. Reference implementation, unmaintained. |
| [`knowledge-work-plugins`](https://github.com/anthropics/knowledge-work-plugins) | Plugins for Claude Cowork, one per function: sales, finance, legal, HR, marketing, … and also `engineering` (`incident-response`, `standup`, `deploy-checklist`, `tech-debt`, `system-design`, …) and `product-management`. |

## Analysis

**Where Octopus already overlaps.** The engineering-workflow core is covered:
`code-review` / `pr-review-toolkit` / `feature-dev` / `commit-commands` /
`code-simplifier` map to `pr-review`, `codereview`, `dev-flow`, `commit` and
`/simplify`; `claude-md-management` maps to `propose-knowledge-update` +
`review-proposals` + `audit-config`; `security-guidance` maps to the
`detect-secrets` / `destructive-guard` hooks plus `audit-security`;
`skill-creator` to `scaffold-skill`; `webapp-testing` to `test-e2e`; the
output-style plugins to RM-015. The playground's setup folders are empty today,
so there is nothing there to copy yet.

**The real gaps fall into three groups.**

1. *Distribution and ecosystem.* Every one of these repos ships a
   `.claude-plugin/` manifest; Octopus is only installable as a submodule plus
   `setup.sh`. Separately, LSP was parked (Cluster 15, Tier B) on the premise
   that it needs a bespoke MCP wrapper per stack. The official marketplace now
   ships `typescript-lsp`, `csharp-lsp` and `pyright-lsp` — exactly the
   `stack-*` bundles — which removes the premise. The same "recommend, don't
   rebuild" logic applies to the document-format skills.
2. *Engineering-leadership skills.* `knowledge-work-plugins/engineering` and two
   marketplace plugins (`receipts`, `project-artifact`) cover ground the
   manager-multiplier initiative (Cluster 16) wants but does not yet have:
   incident response, standups, a personal impact report, a publishable living
   status page.
3. *Smaller capability ideas.* Natural-language hook authoring (`hookify`),
   behavioral-equivalence proof for migrations (`code-modernization`), the
   Managed Agents launch flow, and a handful of low-stakes items (ralph loop,
   UI mods, brand/theme skills).

## Identified Items

| ID | Title | Priority | Effort |
|----|-------|----------|--------|
| RM-194 | Recommend the official LSP plugins from the `stack-*` bundles (unpark LSP) | 🔴 High | low |
| RM-195 | Ship Octopus as a Claude Code plugin marketplace alongside the submodule | 🔴 High | high |
| RM-196 | `incident-response` skill for the tech-lead bundle | 🟡 Medium | medium |
| RM-197 | `standup` skill — a team standup digest from git, PRs and the roadmap | 🟡 Medium | low |
| RM-198 | Personal impact report from session transcripts | 🟡 Medium | medium |
| RM-199 | Publishable living status page for `context-status` / `knowledge-briefing` | 🟡 Medium | medium |
| RM-200 | Recommend Anthropic's document and MCP skills instead of reimplementing them | 🟡 Medium | trivial |
| RM-201 | Interview → Managed Agent → scheduled deployment flow | 🟢 Low | high |
| RM-202 | Author hooks from natural-language intent | 🟢 Low | medium |
| RM-203 | Behavioral-equivalence proof for `refactor-deepen` migrations | 🟢 Low | medium |
| RM-204 | Evaluate the low-stakes leftovers: ralph loop, UI mods, brand/theme skills | 🟢 Low | low |

**Decision (2026-11-29, after review):** RM-196..199 are built **natively**,
not recommended as plugins. Each ships as an `octopus <cmd>` core
(`incident`, `standup`, `impact`, `status-page`) plus a thin skill, so they
work in every assistant Octopus delivers to (Claude Code, Codex, Copilot,
Gemini, OpenCode). The plugins named above remain references, not
dependencies. `project-artifact` in particular needs Claude Code's Artifact
tool and a claude.ai login, which rules it out as a cross-assistant answer.

## Discarded Items

| Title | Reason |
|-------|--------|
| Messaging channels (Telegram / Discord / iMessage) as an output for briefings | Excluded by the maintainer during review. |
| Sales, finance, legal, HR, bio-research, small-business plugins | Out of scope — Octopus targets engineering teams; these are Cowork knowledge-worker personas. |
| Copying the playground's `CLAUDE.md` / hooks / settings examples | Nothing to copy yet — those folders contain only a README. |
| Re-implementing `code-review`, `feature-dev`, `claude-md-management`, `security-guidance`, `skill-creator`, output styles | Already covered by existing Octopus skills, hooks and RM-015. |
