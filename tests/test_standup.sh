#!/usr/bin/env bash
# tests/test_standup.sh — standup digest core (RM-197).
# Behavioral fixtures (temp git repos + a stub gh) + structural checks on the SKILL.md.
set -uo pipefail   # not -e: a failing check must not abort the suite

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"
export SU_STATE_DIR="${TMPDIR:-/tmp}/su-state-$$"   # isolate watermark from real user config


FIXTURES=()
trap 'rm -rf "${FIXTURES[@]}" "$SU_STATE_DIR"' EXIT

make_repo() {
  local d; d="$(mktemp -d)"; FIXTURES+=("$d")
  git -C "$d" init -q -b main
  git -C "$d" config user.email alice@example.com; git -C "$d" config user.name Alice
  git -C "$d" commit -q --allow-empty -m "feat: alice ships payments retry"
  git -C "$d" -c user.email=bob@example.com -c user.name=Bob commit -q --allow-empty -m "fix: bob fixes checkout"
  echo "$d"
}

# A stub gh: authenticated, canned PR lines already in the core's output shape
# (the real gh applies --jq; the stub returns what that filter would produce).
make_gh() {
  local bin; bin="$(mktemp -d)"; FIXTURES+=("$bin")
  cat >"$bin/gh" <<'GH'
#!/usr/bin/env bash
[[ "$1" == auth ]] && exit 0
if [[ "$*" == *"--state open"* ]]; then
  echo "blocked|alice|#12|Retry webhook (changes requested)"
  echo "awaiting-review|alice|#13|Fee disclosure copy"
elif [[ "$*" == *"--state merged"* ]]; then
  echo "done|alice|#11|Payments retry (merged)"
fi
GH
  chmod +x "$bin/gh"; echo "$bin"
}

standup() { local dir="$1"; shift; ( cd "$dir" && bash "$OCTOPUS_DIR/cli/octopus.sh" standup "$@" ); }


REPO="$(make_repo)"
NO_GH="$(mktemp -d)"; FIXTURES+=("$NO_GH")
GH_BIN="$(make_gh)"

# --- git-only (no gh) -------------------------------------------------------
out_self()  { SU_GH="$NO_GH/gh" standup "$REPO" --since "1 day"; }
t_self_commit()     { has_re '^done\|alice@example\.com\|.*@[0-9a-f]+\|feat: alice ships' out_self; }
t_self_excludes()   { lacks 'bob fixes' out_self; }
out_team()          { SU_GH="$NO_GH/gh" standup "$REPO" --team --since "1 day"; }
t_team_includes()   { has 'bob fixes checkout' out_team; }
t_no_gh_status()    { has_re '^status\|-\|.*\|unavailable:gh$' out_self; }

check "self: own commits are 'done'"                 t_self_commit
check "self: other authors' commits are excluded"    t_self_excludes
check "--team: includes every author"                t_team_includes
check "no gh: reports unavailable:gh, never silent"  t_no_gh_status

# --- gh present -------------------------------------------------------------
with_gh() { SU_GH="$GH_BIN/gh" standup "$REPO" --since "1 day"; }
t_gh_blocked()   { has "blocked|alice|$(basename "$REPO")#12|Retry webhook (changes requested)" with_gh; }
t_gh_awaiting()  { has_re '^awaiting-review\|alice\|.*#13\|' with_gh; }
t_gh_merged()    { has 'Payments retry (merged)' with_gh; }
t_gh_ok()        { has_re '^status\|-\|.*\|ok$' with_gh; }
as_bob()         { SU_GH="$GH_BIN/gh" standup "$REPO" --author bob@example.com --since "1 day"; }
t_login_unknown() { has 'unavailable:gh-login' as_bob; }

check "gh: changes-requested PR is 'blocked'"            t_gh_blocked
check "gh: open PR under review is 'awaiting-review'"    t_gh_awaiting
check "gh: merged PR is 'done'"                          t_gh_merged
check "gh: status ok"                                    t_gh_ok
check "--author email without --login: PRs flagged unavailable" t_login_unknown

# --- branches + roadmap -----------------------------------------------------
t_branch_in_progress() {
  git -C "$REPO" checkout -q -b feat/refunds
  git -C "$REPO" commit -q --allow-empty -m "wip: refunds"
  git -C "$REPO" checkout -q main
  has_re '^in-progress\|alice@example\.com\|.*:feat/refunds\|' out_self
}
t_roadmap_blocked() {
  mkdir -p "$REPO/docs"
  printf '### RM-001 — Ship refunds\n\n- **Status:** blocked\n\n### RM-002 — Other\n\n- **Status:** proposed\n' >"$REPO/docs/roadmap.md"
  local o; o="$(SU_GH="$NO_GH/gh" standup "$REPO" --since "1 day")"
  grep -q '^blocked|roadmap|.*:RM-001|Ship refunds' <<<"$o" && ! grep -q 'RM-002' <<<"$o"
}
check "unmerged local branch is 'in-progress'"   t_branch_in_progress
check "roadmap item marked blocked is 'blocked'" t_roadmap_blocked

# --- watermark --------------------------------------------------------------
t_watermark_user_scoped() {
  rm -rf "$SU_STATE_DIR"
  SU_GH="$GH_BIN/gh" standup "$REPO" >/dev/null
  [[ -n "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" && ! -e "$REPO/.octopus" ]]
}
t_since_does_not_advance() {
  rm -rf "$SU_STATE_DIR"
  SU_GH="$NO_GH/gh" standup "$REPO" --since "1 day" >/dev/null
  [[ -z "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" ]]
}
t_watermark_advances() {
  rm -rf "$SU_STATE_DIR"
  sleep 1   # git --since is inclusive: keep the fixture commits strictly before the watermark
  SU_GH="$GH_BIN/gh" standup "$REPO" >/dev/null
  ! has_re '^done\|[^|]*\|[^|]*@' env SU_GH="$GH_BIN/gh" bash -c "cd '$REPO' && bash '$OCTOPUS_DIR/cli/octopus.sh' standup"
}
t_watermark_held_on_query_failure() {
  local bin; bin="$(mktemp -d)"; FIXTURES+=("$bin")
  printf '#!/usr/bin/env bash\n[[ "$1" == auth ]] && exit 0\nexit 1\n' >"$bin/gh"; chmod +x "$bin/gh"
  rm -rf "$SU_STATE_DIR"
  has 'unavailable:gh-query' env SU_GH="$bin/gh" bash -c "cd '$REPO' && bash '$OCTOPUS_DIR/cli/octopus.sh' standup" \
    && [[ -z "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" ]]
}
t_open_query_failure() {
  local bin; bin="$(mktemp -d)"; FIXTURES+=("$bin")
  printf '#!/usr/bin/env bash\n[[ "$1" == auth ]] && exit 0\n[[ "$*" == *"--state open"* ]] && exit 1\necho "done|alice|#11|Merged (merged)"\n' >"$bin/gh"; chmod +x "$bin/gh"
  rm -rf "$SU_STATE_DIR"
  has 'unavailable:gh-query' env SU_GH="$bin/gh" bash -c "cd '$REPO' && bash '$OCTOPUS_DIR/cli/octopus.sh' standup" \
    && [[ -z "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" ]]
}
t_merged_query_failure() {
  local bin; bin="$(mktemp -d)"; FIXTURES+=("$bin")
  printf '#!/usr/bin/env bash\n[[ "$1" == auth ]] && exit 0\n[[ "$*" == *"--state merged"* ]] && exit 1\necho "awaiting-review|alice|#13|Open"\n' >"$bin/gh"; chmod +x "$bin/gh"
  rm -rf "$SU_STATE_DIR"
  has 'unavailable:gh-query' env SU_GH="$bin/gh" bash -c "cd '$REPO' && bash '$OCTOPUS_DIR/cli/octopus.sh' standup" \
    && [[ -z "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" ]]
}
t_watermark_moves_without_gh() {
  rm -rf "$SU_STATE_DIR"
  SU_GH="$NO_GH/gh" standup "$REPO" >/dev/null
  [[ -n "$(ls -A "$SU_STATE_DIR" 2>/dev/null)" ]]
}
check "watermark: user-scoped, never written into the repo" t_watermark_user_scoped
check "watermark: --since does not advance it"              t_since_does_not_advance
check "watermark: second run starts where the first ended"  t_watermark_advances
check "watermark: held when a PR query failed"              t_watermark_held_on_query_failure
check "watermark: moves when gh is not set up (never stuck)" t_watermark_moves_without_gh
check "a failed open-PR query alone is reported and holds the watermark" t_open_query_failure
check "a failed merged-PR query alone is reported and holds the watermark" t_merged_query_failure

# --- errors -----------------------------------------------------------------
t_bad_since()  { ! standup "$REPO" --since "not a window" 2>/dev/null; }
t_not_repo()   { local d; d="$(mktemp -d)"; FIXTURES+=("$d"); has 'unavailable:not-a-repo' standup "$d" --repo "$d"; }
t_registered() { grep -q '^standup|' "$OCTOPUS_DIR/cli/lib/commands.default"; }
check "invalid --since is rejected"        t_bad_since
check "non-repo path reports not-a-repo"   t_not_repo
t_no_commits() { local d; d="$(mktemp -d)"; FIXTURES+=("$d"); git -C "$d" init -q; has 'unavailable:no-commits' standup "$d" --team; }
check "repo without commits reports no-commits (and exits 0)" t_no_commits
check "registered in commands.default"     t_registered

# --- skill + docs -----------------------------------------------------------
SKILL="$OCTOPUS_DIR/skills/standup/SKILL.md"
check "SKILL.md exists"                    test -f "$SKILL"
check "frontmatter name is standup"        grep -q '^name: standup$' "$SKILL"
check "narration runs on the cheap tier"   grep -q '^model: haiku$' "$SKILL"
check "skill drives the octopus standup core" grep -q 'octopus standup' "$SKILL"
check "skill requires grounded refs"       grep -qiE 'grounding|cite' "$SKILL"
check "skill never reports unavailable as empty" grep -qi 'unavailable' "$SKILL"
check "registered in tech-lead bundle"     grep -qx ' *- standup.*' "$OCTOPUS_DIR/bundles/tech-lead.yml"
check "slash command exists"               test -f "$OCTOPUS_DIR/commands/standup.md"
check "slash command delegates to the skill" grep -q 'skills/standup/SKILL.md' "$OCTOPUS_DIR/commands/standup.md"
check "listed in the site commands index"  grep -q '/octopus:standup' "$OCTOPUS_DIR/docs/site/commands/index.mdx"
check "site doc (EN) exists"               test -f "$OCTOPUS_DIR/docs/site/skills/standup.mdx"
check "site doc (pt-br) exists"            test -f "$OCTOPUS_DIR/docs/site/pt-br/skills/standup.mdx"

summary standup
