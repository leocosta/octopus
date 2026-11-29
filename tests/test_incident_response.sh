#!/usr/bin/env bash
# tests/test_incident_response.sh — incident record core + skill (RM-196).
set -uo pipefail   # not -e: a failing check must not abort the suite

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"

FIXTURES=()
trap 'rm -rf "${FIXTURES[@]}"' EXIT
new_repo() { local d; d="$(mktemp -d)"; FIXTURES+=("$d"); git -C "$d" init -q; echo "$d"; }

REPO="$(new_repo)"
PRIV="$(mktemp -d)"; FIXTURES+=("$PRIV")
export IN_PRIVATE_BASE="$PRIV"
inc() { ( cd "$REPO" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident "$@" ); }
dir_of() { ls -d "$REPO"/docs/incidents/*/ | head -1; }

# --- open -------------------------------------------------------------------
t_new()        { has 'incident|' inc new "Checkout 500s" --sev SEV2 --ic Dana; }
t_meta()       { local d; d="$(dir_of)"; grep -q '^severity: SEV2$' "$d/meta.yml" && grep -q '^status: open$' "$d/meta.yml" && grep -q '^commander: "Dana"$' "$d/meta.yml"; }
t_utc()        { grep -qE '^opened: [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$' "$(dir_of)/meta.yml"; }
t_timeline()   { grep -qE '^- [0-9TZ:-]+ — Opened as SEV2: Checkout 500s$' "$(dir_of)/timeline.md"; }
t_bad_sev()    { ! inc new "x" --sev SEV9; }
t_no_title()   { ! inc new --sev SEV3; }
t_unique_id()  { inc new "Checkout 500s" --sev SEV3 >/dev/null; [[ "$(ls -d "$REPO"/docs/incidents/*/ | wc -l)" -eq 2 ]]; }
check "new: opens an incident"                         t_new
check "new: meta.yml carries severity, status, commander" t_meta
check "new: opened timestamp is UTC ISO-8601"          t_utc
check "new: first timeline entry records the opening"  t_timeline
check "new: rejects a severity outside SEV1..4"        t_bad_sev
check "new: requires a title"                          t_no_title
check "new: same title on the same day gets a unique id" t_unique_id

# --- yaml safety ------------------------------------------------------------
t_yaml() {
  local r; r="$(new_repo)"
  ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new 'API: "down" | now' --sev SEV1 >/dev/null )
  python3 -I -c 'import sys,yaml; d=yaml.safe_load(open(sys.argv[1])); assert d["title"]=="API: \"down\" / now", d' "$(ls "$r"/docs/incidents/*/meta.yml)"
}
if python3 -c 'import yaml' 2>/dev/null; then check "meta.yml stays valid YAML with quotes/colons in the title" t_yaml; fi

# --- update / close ---------------------------------------------------------
ID="$(basename "$(dir_of)")"
t_update()        { inc update "Rolled back v2.3" --status mitigated --id "$ID" >/dev/null && grep -q '\[mitigated\] Rolled back v2.3' "$REPO/docs/incidents/$ID/timeline.md" && grep -q '^status: mitigated$' "$REPO/docs/incidents/$ID/meta.yml"; }
t_append_only()   { local before; before="$(head -5 "$REPO/docs/incidents/$ID/timeline.md")"; inc update "Monitoring" --id "$ID" >/dev/null; [[ "$(head -5 "$REPO/docs/incidents/$ID/timeline.md")" == "$before" ]]; }
t_bad_status()    { ! inc update "x" --status resolved --id "$ID"; }
t_close()         { inc close "Fixed upstream" --id "$ID" >/dev/null && grep -q '^status: resolved$' "$REPO/docs/incidents/$ID/meta.yml" && ! grep -q '^resolved: null$' "$REPO/docs/incidents/$ID/meta.yml"; }
t_no_update_closed() { ! inc update "late note" --id "$ID"; }
t_bad_id()        { ! inc update "x" --id "../../etc"; }
check "update: appends a note and moves the status"    t_update
check "update: the timeline is append-only"            t_append_only
check "update: 'resolved' only via close"              t_bad_status
check "close: resolves with a UTC timestamp"           t_close
check "close: a resolved incident takes no updates"    t_no_update_closed
check "rejects an id with path traversal"              t_bad_id

# --- postmortem -------------------------------------------------------------
t_pm()        { has '|created' inc postmortem --id "$ID"; }
t_pm_facts()  { local f="$REPO/docs/incidents/$ID/postmortem.md"; grep -q '| \*\*Severity\*\* | SEV2 |' "$f" && grep -q 'Rolled back v2.3' "$f" && ! grep -q '{{' "$f"; }
t_pm_blameless() { grep -qi 'blameless' "$REPO/docs/incidents/$ID/postmortem.md"; }
t_pm_keep()   { echo "edited" >>"$REPO/docs/incidents/$ID/postmortem.md"; has '|exists' inc postmortem --id "$ID" && grep -q edited "$REPO/docs/incidents/$ID/postmortem.md"; }
t_pm_latest() { has '|created' inc postmortem; }
check "postmortem: scaffolds postmortem.md"                    t_pm
check "postmortem: facts filled from meta + timeline"          t_pm_facts
check "postmortem: template is blameless"                      t_pm_blameless
check "postmortem: never overwrites an existing postmortem"    t_pm_keep
check "postmortem: defaults to the latest incident, even resolved" t_pm_latest

# --- list + private ---------------------------------------------------------
t_list_open()  { local o; o="$(inc list)"; ! grep -q "^$ID|" <<<"$o"; }
t_list_all()   { has "$ID|SEV2|resolved|" inc list --all; }
t_private()    { inc new "Credential leak" --sev SEV1 --private >/dev/null; [[ -n "$(ls "$PRIV"/*/ 2>/dev/null)" ]] && ! grep -rq 'Credential leak' "$REPO/docs"; }
t_private_list() { has 'Credential leak' inc list --private; }
check "list: hides resolved incidents by default"   t_list_open
check "list --all: includes resolved incidents"     t_list_all
check "--private: stored outside the repo"          t_private
check "--private: listed from the private root"     t_private_list

t_no_follow_timeline() {
  local r out; r="$(new_repo)"; out="$(mktemp)"; FIXTURES+=("$out")
  ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new "Linked" --sev SEV3 >/dev/null )
  local d; d="$(ls -d "$r"/docs/incidents/*/)"; rm "$d/timeline.md"; ln -s "$out" "$d/timeline.md"
  ! ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident update "x" ) 2>/dev/null && [[ ! -s "$out" ]]
}
t_no_follow_postmortem() {
  local r target; r="$(new_repo)"; target="$(mktemp -d)/created-elsewhere"; FIXTURES+=("$(dirname "$target")")
  ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new "Linked" --sev SEV3 >/dev/null )
  ln -s "$target" "$(ls -d "$r"/docs/incidents/*/)postmortem.md"
  ! ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident postmortem ) 2>/dev/null && [[ ! -e "$target" ]]
}
t_linked_docs_refused() {
  local r elsewhere; r="$(new_repo)"; elsewhere="$(mktemp -d)"; FIXTURES+=("$elsewhere")
  ln -s "$elsewhere" "$r/docs"
  ! ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new "Escape" --sev SEV3 ) 2>/dev/null && [[ -z "$(ls -A "$elsewhere")" ]]
}
t_linked_docs_resolve_refused() {
  local r elsewhere; r="$(new_repo)"; elsewhere="$(mktemp -d)"; FIXTURES+=("$elsewhere")
  mkdir -p "$elsewhere/incidents/2026-01-01-x"; printf 'status: open\n' >"$elsewhere/incidents/2026-01-01-x/meta.yml"
  ln -s "$elsewhere" "$r/docs"
  ! ( cd "$r" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident update "x" ) 2>/dev/null && [[ ! -e "$elsewhere/incidents/2026-01-01-x/timeline.md" ]]
}
check "refuses a linked docs/ on create"   t_linked_docs_refused
check "refuses a linked docs/ on update"   t_linked_docs_resolve_refused
check "refuses to append through a linked timeline"   t_no_follow_timeline
check "refuses to create a postmortem through a link" t_no_follow_postmortem

t_from_subdir() {
  local r; r="$(new_repo)"; mkdir -p "$r/src/deep"
  ( cd "$r/src/deep" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new "From a subdir" --sev SEV3 >/dev/null )
  [[ -n "$(ls "$r"/docs/incidents/ 2>/dev/null)" && ! -e "$r/src/deep/docs" ]] \
    && ( cd "$r/src" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident list ) | grep -q 'From a subdir'
}
t_private_per_repo() {
  local a b; a="$(mktemp -d)/api"; b="$(mktemp -d)/api"; FIXTURES+=("$(dirname "$a")" "$(dirname "$b")")
  mkdir -p "$a" "$b"; git -C "$a" init -q; git -C "$b" init -q
  ( cd "$a" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident new "Only in A" --sev SEV2 --private >/dev/null )
  ! ( cd "$b" && bash "$OCTOPUS_DIR/cli/octopus.sh" incident list --private ) | grep -q 'Only in A'
}
check "records land at the repo root from any subdirectory" t_from_subdir
check "--private: two repos with the same name do not share a store" t_private_per_repo

check "registered in commands.default" grep -q '^incident|' "$OCTOPUS_DIR/cli/lib/commands.default"

# --- skill + docs -----------------------------------------------------------
SKILL="$OCTOPUS_DIR/skills/incident-response/SKILL.md"
check "SKILL.md exists"                          test -f "$SKILL"
check "frontmatter name is incident-response"    grep -q '^name: incident-response$' "$SKILL"
check "not cheap-tiered (reasoning skill)"       bash -c "! grep -qE '^model: (haiku|sonnet)$' '$SKILL'"
check "skill drives the octopus incident core"   grep -q 'octopus incident' "$SKILL"
check "skill covers triage, update and postmortem" grep -qE 'Triage' "$SKILL"
check "action items are proposed, not written silently" grep -qiE 'confirm' "$SKILL"
check "hands the fix to debug"                   grep -q 'octopus:debug' "$SKILL"
check "routes non-obvious causes to knowledge/"  grep -q 'knowledge/' "$SKILL"
check "postmortem template exists"               test -f "$OCTOPUS_DIR/skills/incident-response/templates/postmortem.md"
check "registered in tech-lead bundle"           grep -qx ' *- incident-response.*' "$OCTOPUS_DIR/bundles/tech-lead.yml"
check "slash command exists"               test -f "$OCTOPUS_DIR/commands/incident-response.md"
check "slash command delegates to the skill" grep -q 'skills/incident-response/SKILL.md' "$OCTOPUS_DIR/commands/incident-response.md"
check "listed in the site commands index"  grep -q '/octopus:incident-response' "$OCTOPUS_DIR/docs/site/commands/index.mdx"
check "site doc (EN) exists"                     test -f "$OCTOPUS_DIR/docs/site/skills/incident-response.mdx"
check "site doc (pt-br) exists"                  test -f "$OCTOPUS_DIR/docs/site/pt-br/skills/incident-response.mdx"

summary incident-response
