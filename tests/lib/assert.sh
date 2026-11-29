#!/usr/bin/env bash
# tests/lib/assert.sh — shared assertions for behavioral shell tests.
#
# Source after `set -uo pipefail`. Counts into PASS/FAIL.
#
# Why "capture first, then grep": `cmd | grep -q` under pipefail fails when
# grep exits on the first match and cmd dies of SIGPIPE — a matching test
# reported as a failure. Every helper here captures the output fully first.

PASS="${PASS:-0}"; FAIL="${FAIL:-0}"

# check <description> <command...> — pass when the command exits 0.
check() {
  local desc="$1"; shift
  if "$@" &>/dev/null; then echo "PASS: $desc"; PASS=$((PASS + 1))
  else echo "FAIL: $desc"; FAIL=$((FAIL + 1)); fi
}

# has <fixed-string> <command...> — the command's stdout+stderr contains it.
has()    { local o; o="$("${@:2}" 2>&1)"; grep -qF -- "$1" <<<"$o"; }
# lacks <fixed-string> <command...> — it does not.
lacks()  { local o; o="$("${@:2}" 2>&1)"; ! grep -qF -- "$1" <<<"$o"; }
# has_re <extended-regex> <command...>
has_re() { local o; o="$("${@:2}" 2>&1)"; grep -qE -- "$1" <<<"$o"; }
# contains <fixed-string> <text> — for output already captured in a variable.
contains() { grep -qF -- "$1" <<<"$2"; }
lacks_text() { ! grep -qF -- "$1" <<<"$2"; }

# summary <name> — print the tally and return non-zero on any failure.
summary() {
  echo "-----------------------------------------"
  echo "$1: $PASS passed, $FAIL failed"
  [[ "$FAIL" -eq 0 ]]
}
