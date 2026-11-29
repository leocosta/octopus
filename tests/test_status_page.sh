#!/usr/bin/env bash
# tests/test_status_page.sh — status-page renderer + write-guard (RM-199).
set -uo pipefail   # not -e: a failing check must not abort the suite

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"

FIXTURES=()
trap 'rm -rf "${FIXTURES[@]}"' EXIT

WS="$(mktemp -d)"; FIXTURES+=("$WS")
REPO="$(mktemp -d)"; FIXTURES+=("$REPO")
export SP_USER_YML="$WS/no-user.yml" KR_USER_YML="$WS/no-user.yml" KR_PROJECT_YML="$WS/no-project.yml"
mkdir -p "$WS/projects/checkout-revamp" "$WS/contexts/payments"
cat >"$WS/projects/checkout-revamp/state.md" <<'MD'
<!-- updated: 2026-11-20 · sources: [sources/a.md] -->
# Current state — checkout-revamp

## Status by workstream

- API migration — 60% done (src: sources/a.md#L3)

## Blockers

- Fee copy not approved — owner: Dana — since 2026-11-18 (src: sources/a.md#L7)
- <script>alert(1)</script> injected (src: sources/a.md#L9)

## Decisions

- Keep the legacy webhook until Q1 (src: sources/a.md#L12)

## System & area map

## Actions

- Ship retry flag — owner: Sam — due: 2026-12-01 (src: sources/a.md#L15)

## Political risk

- Finance lead is skeptical of the timeline (src: sources/a.md#L20)
MD
printf '# Current state — payments\n\n## Blockers\n\n- Card BIN table stale (src: sources/b.md#L1)\n' >"$WS/contexts/payments/state.md"

sp() { ( cd "$REPO" && CONSIGLIERE_WORKSPACE="$WS" bash "$OCTOPUS_DIR/cli/octopus.sh" status-page "$@" ); }
PAGE="$WS/projects/checkout-revamp/status.html"

# --- render -----------------------------------------------------------------
t_renders_beside_state() { sp --project checkout-revamp && [[ -f "$PAGE" ]]; }
t_self_contained()  { ! grep -qiE '<script|<link|src="http|href="http' "$PAGE"; }
t_escapes_html()    { grep -qF '&lt;script&gt;alert(1)&lt;/script&gt;' "$PAGE"; }
t_keeps_src()       { grep -qF 'src: sources/a.md#L7' "$PAGE"; }
t_attention_first() { local o; o="$(cat "$PAGE")"; [[ "${o%%Status by workstream*}" == *Blockers* ]]; }
t_empty_section()   { grep -qF 'Nothing recorded.' "$PAGE"; }
t_dark_mode()       { grep -qF 'prefers-color-scheme: dark' "$PAGE"; }
t_title()           { grep -qF '<title>checkout-revamp</title>' "$PAGE"; }
check "renders status.html beside the project's state.md" t_renders_beside_state
check "page is self-contained (no scripts, no external assets)" t_self_contained
check "source text is HTML-escaped"                t_escapes_html
check "every item keeps its (src: …) anchor"       t_keeps_src
check "blockers render before workstream status"   t_attention_first
check "an empty section says 'Nothing recorded.'"  t_empty_section
check "page supports dark mode"                    t_dark_mode
check "page title is the node name"                t_title

# --- political risk is opt-in -----------------------------------------------
t_private_off() { ! grep -q 'Finance lead' "$PAGE"; }
t_private_on()  { sp --project checkout-revamp --include-political-risk >/dev/null && grep -q 'Finance lead' "$PAGE"; }
check "political risk is left out by default"        t_private_off
check "--include-political-risk renders it"          t_private_on

# --- change summary ---------------------------------------------------------
t_diff_added() {
  sp --project checkout-revamp >/dev/null
  printf -- '- Legal review pending (src: sources/c.md#L1)\n' >>"$WS/projects/checkout-revamp/state.md"
  has 'added|Political risk|Legal review pending' sp --project checkout-revamp --include-political-risk
}
t_diff_unchanged() { sp --project checkout-revamp >/dev/null; has 'unchanged|-|-' sp --project checkout-revamp; }
check "re-render reports added items"   t_diff_added
check "re-render reports unchanged"     t_diff_unchanged

# --- context + guards -------------------------------------------------------
t_context()      { sp --context payments >/dev/null && grep -q 'Card BIN table' "$WS/contexts/payments/status.html"; }
t_guard_out()    { ! sp --project checkout-revamp --out "$REPO/leak.html" && [[ ! -e "$REPO/leak.html" ]]; }
t_guard_dotdot() { ! sp --project ../../etc; }
t_no_ws()        { ! ( cd "$REPO" && env -u CONSIGLIERE_WORKSPACE bash "$OCTOPUS_DIR/cli/octopus.sh" status-page --project x ) 2>/dev/null; }
t_no_state()     { has 'digest-source' sp --project missing; }
check "renders a context node"                         t_context
check "write-guard: --out outside the workspace is refused" t_guard_out
check "rejects a target with '..'"                     t_guard_dotdot
check "refuses when consigliere.workspace is unset"    t_no_ws
check "missing state.md points at digest-source"       t_no_state

# --- user manifest resolution ----------------------------------------------
t_user_yml() {
  printf 'consigliere:\n  workspace: "%s"\n' "$WS" >"$WS/user.yml"
  ( cd "$REPO" && env -u CONSIGLIERE_WORKSPACE SP_USER_YML="$WS/user.yml" bash "$OCTOPUS_DIR/cli/octopus.sh" status-page --context payments )
}
check "resolves consigliere.workspace from the user manifest" t_user_yml

# --- roadmap mode -----------------------------------------------------------
t_roadmap() {
  mkdir -p "$REPO/docs"
  printf '### Cluster 1 — Demo\n\n### RM-001 — Ship <b>it</b>\n\n- **Priority:** 🔴 High\n- **Effort:** low\n- **Status:** blocked\n' >"$REPO/docs/roadmap.md"
  sp --roadmap >/dev/null
  local f="$REPO/.octopus/status/roadmap.html"
  grep -qF 'Ship &lt;b&gt;it&lt;/b&gt;' "$f" && grep -qF '<h2>Blocked</h2>' "$f"
}
t_roadmap_gitignored() { grep -qxF '.octopus/status/' "$REPO/.gitignore"; }
check "roadmap mode renders clusters and a Blocked strip" t_roadmap
check "roadmap output dir is self-gitignored"            t_roadmap_gitignored

t_link_out_replaced() {
  local victim; victim="$(mktemp)"; FIXTURES+=("$victim"); echo "keep" >"$victim"
  rm -f "$REPO/.octopus/status/roadmap.html"; ln -s "$victim" "$REPO/.octopus/status/roadmap.html"
  sp --roadmap >/dev/null && [[ "$(cat "$victim")" == keep && ! -L "$REPO/.octopus/status/roadmap.html" ]]
}
t_link_dir_refused() {
  local r elsewhere; r="$(mktemp -d)"; elsewhere="$(mktemp -d)"; FIXTURES+=("$r" "$elsewhere")
  mkdir -p "$r/docs"; cp "$REPO/docs/roadmap.md" "$r/docs/"; ln -s "$elsewhere" "$r/.octopus"
  ! ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" status-page --roadmap ) 2>/dev/null && [[ -z "$(ls -A "$elsewhere")" ]]
}
t_state_link_replaced() {
  local victim; victim="$(mktemp)"; FIXTURES+=("$victim"); echo "keep" >"$victim"
  rm -f "$PAGE"; ln -s "$victim" "$PAGE"
  sp --project checkout-revamp >/dev/null; [[ "$(cat "$victim")" == keep ]]
}
check "a linked output file is replaced, not followed"  t_link_out_replaced
check "a linked .octopus/ directory is refused"        t_link_dir_refused
check "state mode never writes through a linked page"  t_state_link_replaced

check "registered in commands.default" grep -q '^status-page|' "$OCTOPUS_DIR/cli/lib/commands.default"

# --- skill + docs -----------------------------------------------------------
SKILL="$OCTOPUS_DIR/skills/status-page/SKILL.md"
check "SKILL.md exists"                    test -f "$SKILL"
check "frontmatter name is status-page"    grep -q '^name: status-page$' "$SKILL"
check "skill cites the write-guard"        grep -qi 'write-guard' "$SKILL"
check "skill drives the octopus status-page core" grep -q 'octopus status-page' "$SKILL"
check "registered in consigliere bundle"   grep -qx ' *- status-page.*' "$OCTOPUS_DIR/bundles/consigliere.yml"
check "registered in knowledge bundle"     grep -qx ' *- status-page.*' "$OCTOPUS_DIR/bundles/knowledge.yml"
check "slash command exists"               test -f "$OCTOPUS_DIR/commands/status-page.md"
check "slash command delegates to the skill" grep -q 'skills/status-page/SKILL.md' "$OCTOPUS_DIR/commands/status-page.md"
check "listed in the site commands index"  grep -q '/octopus:status-page' "$OCTOPUS_DIR/docs/site/commands/index.mdx"
check "site doc (EN) exists"               test -f "$OCTOPUS_DIR/docs/site/skills/status-page.mdx"
check "site doc (pt-br) exists"            test -f "$OCTOPUS_DIR/docs/site/pt-br/skills/status-page.mdx"

summary status-page
