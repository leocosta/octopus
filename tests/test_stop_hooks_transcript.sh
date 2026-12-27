#!/usr/bin/env bash
# tests/test_stop_hooks_transcript.sh — a transcript with a damaged line (a crash can
# leave one full of NUL bytes) must not fail a Stop hook, nor hide what follows it.
set -uo pipefail

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

user() { printf '{"type":"user","message":{"content":"%s"}}\n' "$1"; }
tool() { printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"%s","input":{"%s":"%s"}}]}}\n' "$1" "$2" "$3"; }
text() { printf '{"type":"assistant","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1"; }
damage() { head -c 300 /dev/zero; echo; echo '{"type":"assistant","mess'; echo '"text"'; echo '{"type":"user","message":"odd"}'; }

# run <hook> <transcript> — in a new repository; sets RC, OUT and REPO.
run() {
  REPO="$(mktemp -d "$WORK/repo.XXXX")"; git -C "$REPO" init -q
  OUT="$(cd "$REPO" && printf '{"transcript_path":"%s"}' "$2" | bash "$OCTOPUS_DIR/hooks/stop/$1.sh" 2>&1)"; RC=$?
}
written() { find "$REPO" -path "$REPO/.git" -prune -o -name '*.md' -exec cat {} +; }

{
  user "no, use the other file"
  tool Read file_path /a.txt; tool Grep pattern needle
  damage
  user "wrong, try again"
  for _ in 1 2; do tool Read file_path /a.txt; tool Grep pattern needle; done
  text "BLOCKING: the total is not rounded"
} > "$WORK/damaged.jsonl"

run propose-knowledge-update "$WORK/damaged.jsonl"
check "propose: a damaged line does not fail the hook"  test "$RC" -eq 0
check "propose: what came before it counts"             contains "no, use the other file" "$(written)"
check "propose: and what came after"                    contains "wrong, try again" "$(written)"
check "propose: reads are counted across it"            contains "3× /a.txt" "$(written)"
check "propose: and searches"                           contains "3× needle" "$(written)"

run review-log-capture "$WORK/damaged.jsonl"
check "review log: a damaged line does not fail the hook" test "$RC" -eq 0
check "review log: a finding after it is kept"          contains "the total is not rounded" "$(written)"

damage > "$WORK/only.jsonl"
run propose-knowledge-update "$WORK/only.jsonl"
check "propose: nothing readable is not an error"       test "$RC" -eq 0
check "propose: and writes no proposal"                 test -z "$(written)"

for i in $(seq 1 20000); do user "no, correction $i"; done > "$WORK/many.jsonl"
run propose-knowledge-update "$WORK/many.jsonl"
check "propose: more corrections than it lists is fine" test "$RC" -eq 0
check "propose: it lists ten"                           contains "Corrections observed (10)" "$(written)"

summary "stop-hooks-transcript"
