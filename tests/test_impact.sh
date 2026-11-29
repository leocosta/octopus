#!/usr/bin/env bash
# tests/test_impact.sh — impact report core, session adapters and renderer (RM-198).
set -uo pipefail   # not -e: a failing check must not abort the suite

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"

FIXTURES=()
trap 'rm -rf "${FIXTURES[@]}"' EXIT
tmp() { local d; d="$(mktemp -d)"; FIXTURES+=("$d"); echo "$d"; }

SECRET="TOP-SECRET-PROMPT-TEXT-$$"
NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
OLD="$(date -u -d '200 days ago' +%Y-%m-%dT%H:%M:%SZ)"

# --- fixture repo: 2 commits by alice (1 co-authored by Claude, 1 by Codex), 1 by bob
REPO="$(tmp)"
git -C "$REPO" init -q -b main
git -C "$REPO" config user.email alice@example.com; git -C "$REPO" config user.name Alice
printf 'a\nb\n' >"$REPO/f.txt"; git -C "$REPO" add f.txt
git -C "$REPO" commit -q -m "feat: one" -m "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
printf 'c\n' >>"$REPO/f.txt"; git -C "$REPO" commit -q -am "feat: two" -m "Co-authored-by: Codex <codex@openai.com>"
git -C "$REPO" -c user.email=bob@example.com commit -q --allow-empty -m "chore: bob"

# --- fixture transcripts
CLAUDE="$(tmp)"; mkdir -p "$CLAUDE/-repo-demo"
cat >"$CLAUDE/-repo-demo/s1.jsonl" <<JSONL
{"type":"user","timestamp":"$NOW","cwd":"/work/demo","message":{"role":"user","content":"$SECRET"}}
{"type":"assistant","timestamp":"$NOW","cwd":"/work/demo","message":{"content":[{"type":"text","text":"$SECRET reply"}]}}
{"type":"user","timestamp":"$NOW","cwd":"/work/demo","message":{"content":[{"type":"tool_result","content":"x"}]}}
{"type":"user","timestamp":"$NOW","cwd":"/work/demo","isMeta":true,"message":{"content":"meta"}}
{"type":"user","timestamp":"$NOW","cwd":"/work/demo","message":{"content":[{"type":"text","text":"second prompt"}]}}
not json at all
JSONL
cat >"$CLAUDE/-repo-demo/old.jsonl" <<JSONL
{"type":"user","timestamp":"$OLD","cwd":"/work/old","message":{"content":"old"}}
JSONL
touch -d '200 days ago' "$CLAUDE/-repo-demo/old.jsonl"
CODEX="$(tmp)"; mkdir -p "$CODEX/2026/11/29"
cat >"$CODEX/2026/11/29/rollout-1.jsonl" <<JSONL
{"type":"session_meta","timestamp":"$NOW","payload":{"cwd":"/work/api"}}
{"type":"response_item","timestamp":"$NOW","payload":{"type":"message","role":"user","content":"injected instructions"}}
{"type":"event_msg","timestamp":"$NOW","payload":{"type":"user_message","message":"$SECRET"}}
JSONL
GEMINI="$(tmp)"
NO_GH="$(tmp)"
OUT="$(tmp)"

impact() {
  ( cd "$REPO" && IM_CLAUDE_DIR="$CLAUDE" IM_CODEX_DIR="$CODEX" IM_GEMINI_DIR="$GEMINI" \
      IM_COPILOT_DIR="/nonexistent" IM_OPENCODE_DIR="/nonexistent" IM_GH="$NO_GH/gh" \
      bash "$OCTOPUS_DIR/cli/octopus.sh" impact --out-dir "$OUT" "$@" )
}
RUN="$(impact --since 30d 2>&1)"
MD="$(cat "$OUT"/impact-*.md 2>/dev/null)"
HTML="$(cat "$OUT"/impact-*.html 2>/dev/null)"

# --- git --------------------------------------------------------------------
check "git: counts only the author's commits"           contains "metric|git|$(basename "$REPO")|commits|2" "$RUN"
check "git: Claude co-authorship from the trailer"      contains "|assisted:claude|1" "$RUN"
check "git: Codex co-authorship from the trailer"       contains "|assisted:codex|1" "$RUN"
check "git: lines added are counted"                    contains "|lines_added|3" "$RUN"
check "gh absent: unavailable, never zero"              contains "status|gh|$(basename "$REPO")|unavailable:gh" "$RUN"

# --- sessions ---------------------------------------------------------------
check "claude: sessions per project"                    contains "metric|claude|demo|sessions|1" "$RUN"
check "claude: prompts exclude tool results and meta"   contains "metric|claude|demo|prompts|2" "$RUN"
check "claude: sessions outside the window are skipped" bash -c "! grep -q 'claude|old|' <<<'$RUN'"
check "codex: real user prompts only (not injected)"    contains "metric|codex|api|prompts|1" "$RUN"
check "codex: project from session_meta cwd"            contains "metric|codex|api|sessions|1" "$RUN"
check "store without adapter: reported unavailable"     contains "status|gemini|*|unavailable:no-adapter" "$RUN"
check "absent stores are not reported"                  bash -c "! grep -q 'status|copilot' <<<'$RUN'"

# --- privacy ----------------------------------------------------------------
check "message text never reaches stdout"               bash -c "! grep -qF '$SECRET' <<<'$RUN'"
check "message text never reaches the markdown"         bash -c "! grep -qF '$SECRET' <<<'$MD'"
check "message text never reaches the HTML"             bash -c "! grep -qF '$SECRET' <<<'$HTML'"
check "report is written outside the repo"              bash -c "[[ -z \$(ls -A '$REPO' | grep -v '^.git\$' | grep -v '^f.txt\$') ]]"

# --- report -----------------------------------------------------------------
check "markdown report written"                         contains "report|md|$OUT/impact-" "$RUN"
check "HTML report written"                             contains "report|html|$OUT/impact-" "$RUN"
check "HTML is self-contained"                          bash -c "! grep -qiE '<script|<link|src=\"http' <<<'$HTML'"
check "report explains unavailable sources"             contains "unavailable:gh — not counted, not zero." "$MD"
check "report says columns do not sum"                  contains "Columns do not sum" "$MD"
check "--no-sessions skips transcripts"                 bash -c "! grep -q 'metric|claude' <<<\"\$(cd '$REPO' && IM_CLAUDE_DIR='$CLAUDE' IM_GH='$NO_GH/gh' bash '$OCTOPUS_DIR/cli/octopus.sh' impact --no-sessions --out-dir '$OUT')\""
BIN="$(tmp)"; git -C "$BIN" init -q; mkdir -p "$BIN/.claude"; printf '\x00\x01\x02' >"$BIN/.claude/blob.bin"
git -C "$BIN" add -A; git -C "$BIN" -c user.email=a@b.c -c user.name=A commit -q -m "chore: add blob"
check "binary file under .claude/ is not counted as co-authorship" lacks_text "assisted:claude" "$(cd "$BIN" && IM_GH="$NO_GH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --no-sessions --author a@b.c --out-dir "$OUT" 2>&1)"
EMPTY="$(tmp)"; git -C "$EMPTY" init -q
check "repo without commits: unavailable, not zero"     contains "status|git|$(basename "$EMPTY")|unavailable:no-commits" "$(cd "$EMPTY" && IM_GH="$NO_GH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --no-sessions --author a@b.c --out-dir "$OUT" 2>&1)"
# partial gh failure: the merged query fails, the others succeed
PGH="$(tmp)"; cat >"$PGH/gh" <<'GH'
#!/usr/bin/env bash
[[ "$1" == auth ]] && exit 0
[[ "$*" == *"--state merged"* ]] && exit 1
echo 3
GH
chmod +x "$PGH/gh"
PARTIAL="$(cd "$REPO" && IM_GH="$PGH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --no-sessions --out-dir "$OUT" 2>&1)"
check "gh partial failure: the failed metric is unavailable, not zero" contains "unavailable:gh-query:prs_merged" "$PARTIAL"
check "gh partial failure: the failed metric is left out"              lacks_text "|prs_merged|" "$PARTIAL"
check "gh partial failure: the other metrics are still reported"       contains "|prs_opened|3" "$PARTIAL"
check "gh partial failure: status is not ok"                           lacks_text "status|gh|$(basename "$REPO")|ok" "$PARTIAL"
BROKEN="$(tmp)"; printf 'import sys\nsys.exit(3)\n' >"$BROKEN/broken.py"
CRASH="$(cd "$REPO" && IM_SESSIONS_PY="$BROKEN/broken.py" IM_GH="$NO_GH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --out-dir "$OUT" 2>&1)"
check "Summary never shows 0 for a failed gh query"   lacks_text "**0** PRs merged" "$(cd "$REPO" && IM_GH="$PGH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --no-sessions --out-dir "$OUT" >/dev/null 2>&1; cat "$(ls -t "$OUT"/impact-*.md | head -1)")"
check "Summary shows — for a gh metric nobody could read" contains "**—** PRs merged" "$(cat "$(ls -t "$OUT"/impact-*.md | head -1)")"
check "Summary shows — for every PR tile when gh is unavailable" contains "**—** PRs opened" "$(cd "$REPO" && IM_GH="$NO_GH/gh" bash "$OCTOPUS_DIR/cli/octopus.sh" impact --no-sessions --out-dir "$OUT" >/dev/null 2>&1; cat "$(ls -t "$OUT"/impact-*.md | head -1)")"
check "a crashed session adapter is reported, not silently dropped" contains "status|sessions|*|unavailable:adapter-error" "$CRASH"
check "invalid --since is rejected"                     bash -c "! (cd '$REPO' && bash '$OCTOPUS_DIR/cli/octopus.sh' impact --since soon --out-dir '$OUT')"
check "registered in commands.default"                  grep -q '^impact|' "$OCTOPUS_DIR/cli/lib/commands.default"

# --- skill + docs -----------------------------------------------------------
SKILL="$OCTOPUS_DIR/skills/impact-report/SKILL.md"
check "SKILL.md exists"                          test -f "$SKILL"
check "frontmatter name is impact-report"        grep -q '^name: impact-report$' "$SKILL"
check "narration runs on the cheap tier"         grep -q '^model: haiku$' "$SKILL"
check "skill drives the octopus impact core"     grep -q 'octopus impact' "$SKILL"
check "skill states metadata-only privacy"       grep -qi 'metadata only' "$SKILL"
check "registered in tech-lead bundle"           grep -qx ' *- impact-report.*' "$OCTOPUS_DIR/bundles/tech-lead.yml"
check "slash command exists"               test -f "$OCTOPUS_DIR/commands/impact-report.md"
check "slash command delegates to the skill" grep -q 'skills/impact-report/SKILL.md' "$OCTOPUS_DIR/commands/impact-report.md"
check "listed in the site commands index"  grep -q '/octopus:impact-report' "$OCTOPUS_DIR/docs/site/commands/index.mdx"
check "site doc (EN) exists"                     test -f "$OCTOPUS_DIR/docs/site/skills/impact-report.mdx"
check "site doc (pt-br) exists"                  test -f "$OCTOPUS_DIR/docs/site/pt-br/skills/impact-report.mdx"

summary impact
