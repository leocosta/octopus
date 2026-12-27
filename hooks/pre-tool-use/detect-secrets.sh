#!/usr/bin/env bash
source "${BASH_SOURCE[0]%/*}/../../cli/lib/python.sh" 2>/dev/null || true
# Detect hardcoded secrets before git commit
# Scans the staged files of the repository each `git commit` runs in, and the
# files the same command adds to that commit — after
# `cd`, `git -C <dir>`, `&&` chains — as parsed by cli/lib/hook_git.py (#249).
# Exit 2 = block the tool use
#
# With --staged it checks only what is staged in the current repository, with no
# command to parse: hooks/git/detect-secrets.sh runs it from git's pre-commit.

set -euo pipefail

HOOK_GIT="${BASH_SOURCE[0]%/*}/../../cli/lib/hook_git.py"
STAGED_ONLY=false
[[ "${1:-}" == --staged ]] && STAGED_ONLY=true
if $STAGED_ONLY; then input=""; else input=$(cat); fi

# Fail open — blocking every Bash call on a machine without Python would make
# it unusable — but never silently: a quiet no-op guard is how #245 hid.
if ! $STAGED_ONLY && [[ -n "${OCTOPUS_PYTHON_MISSING:-}" ]]; then
  echo "WARNING: detect-secrets disabled: no Python 3 to parse the command." >&2
  exit 0
fi

rc=0
if $STAGED_ONLY; then
  commit_dirs="."
else
  commit_dirs=$(printf '%s' "$input" | python3 "$HOOK_GIT" commit-dirs 2>&1) || rc=$?
fi
if [[ $rc -ne 0 ]]; then
  echo "WARNING: detect-secrets could not check this command: ${commit_dirs:-exit $rc}" >&2
  exit 0
fi
commit_dirs=${commit_dirs//$'\r'/}    # a native Windows Python may still emit CRLF
[[ -z "$commit_dirs" ]] && exit 0

# Secret patterns to detect
patterns=(
  'sk-[a-zA-Z0-9]{20,}'                          # OpenAI API keys
  'sk-proj-[a-zA-Z0-9_-]{20,}'                     # OpenAI project keys
  'gh[pousr]_[a-zA-Z0-9]{36}'                      # GitHub tokens
  'github_pat_[a-zA-Z0-9_]{82}'                    # GitHub fine-grained tokens
  'xoxb-[0-9]{10,}-[0-9]{10,}-[a-zA-Z0-9]{24}'   # Slack bot tokens
  'xoxp-[0-9]{10,}-[0-9]{10,}-[a-zA-Z0-9]{24}'   # Slack user tokens
  'xoxa-[a-zA-Z0-9-]{20,}'                         # Slack app tokens
  '(AKIA|ASIA)[0-9A-Z]{16}'                        # AWS access key IDs
  'eyJ[a-zA-Z0-9_-]{20,}\.[a-zA-Z0-9_-]{20,}\.'  # JWT tokens
  'sk_(live|test)_[a-zA-Z0-9]{24,}'                # Stripe secret keys
  'rk_live_[a-zA-Z0-9]{24,}'                       # Stripe restricted keys
  'SG\.[a-zA-Z0-9_-]{22}\.[a-zA-Z0-9_-]{43}'     # SendGrid API keys
  # A key follows the header; code that only compares against it is not a key.
  '-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY( BLOCK)?-----(\s*$|\\[nr]|[a-zA-Z0-9+/]{16})'
  'password\s*[:=]\s*["\x27][^"\x27]{8,}'         # Hardcoded passwords
  'secret\s*[:=]\s*["\x27][^"\x27]{8,}'           # Hardcoded secrets
  'api[_-]?key\s*[:=]\s*["\x27][^"\x27]{8,}'     # Hardcoded API keys
)

# The directories come from a command the user has not approved yet, and may be
# an untrusted clone: never let its config run code here (core.fsmonitor, the
# system config), and never run its hooks.
safe_git() {
  GIT_CONFIG_NOSYSTEM=1 GIT_NO_LAZY_FETCH=1 \
    git -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@"
}

# is_test_path <path> — "test" has to be a word of the path (tests/, a.spec.ts,
# test_a.py, FooTests.cs), not a substring: latest.py and inspector.js are code.
is_test_path() {
  local words='([Tt]ests?|[Ss]pecs?|[Mm]ocks?|[Ff]ixtures?)'
  local delimited="(^|[/._-])_*${words}_*([/._-]|\$)"
  local camel_suffix='[a-z0-9](Tests?|Specs?|Mocks?|Fixtures?)([/.]|$)'
  local camel_prefix='(^|/)([Tt]est|[Mm]ock)[A-Z]'
  [[ "$1" =~ $delimited || "$1" =~ $camel_suffix || "$1" =~ $camel_prefix \
    || "${1##*/}" == conftest.py ]]
}

# find_secrets <content-file> — print the lines matching any pattern.
find_secrets() {
  local pattern
  for pattern in "${patterns[@]}"; do
    grep -nP -e "$pattern" "$1" 2>/dev/null || true
  done
}

# is_exempt <path> — binary files, known safe files and tests.
is_exempt() {
  case "$1" in
    *.png|*.jpg|*.jpeg|*.gif|*.ico|*.svg|*.woff|*.woff2|*.ttf|*.eot|*.lock|*.sum) return 0 ;;
    *.example|*.template|*.md) return 0 ;;
  esac
  is_test_path "$1"
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
found=false

# report <path> <matches> — print the first matches, if there are any.
report() {
  [[ -n "$2" ]] || return 0
  echo "BLOCKED: Potential secret detected in $1:" >&2
  head -3 <<<"$2" | sed 's/^/  /' >&2
  found=true
}

# read_index <toplevel> <path> — the staged content, empty when there is none
# (cat-file, not show: no textconv or filter from the repo's config).
read_index() {
  safe_git -C "$1" cat-file blob ":0:$2" >"$work/index" 2>/dev/null || : >"$work/index"
}

# scan_repo <toplevel> — check the files staged in that repository.
scan_repo() {
  local top="$1" file
  while IFS= read -r -d '' file; do
    is_exempt "$file" && continue
    read_index "$top" "$file"
    report "$file" "$(find_secrets "$work/index")"
  done < <(safe_git -C "$top" diff --cached --name-only -z --diff-filter=ACMRT 2>/dev/null)
}

# scan_working_copy — check the files on stdin (NUL-terminated top level and
# path pairs) that the command itself is about to commit. Lines the index
# already holds are left out: scan_repo covers what is staged, and the rest was
# committed before.
scan_working_copy() {
  local top file path any
  any="$(printf '%s|' "${patterns[@]}")"; any="${any%|}"
  # One grep over all the files first: `git add -A` can name thousands.
  while IFS= read -r -d '' top && IFS= read -r -d '' file; do
    is_exempt "$file" && continue
    # A link is committed as its target's name, not its content.
    [[ -f "$top/$file" && ! -L "$top/$file" ]] && printf '%s\0' "$top/$file"
  done | xargs -0 grep -lsP --null -e "$any" -- /dev/null >"$work/hits" || true
  while IFS= read -r -d '' path; do
    top=$(safe_git -C "${path%/*}" rev-parse --show-toplevel 2>/dev/null) || continue
    file="${path#"$top"/}"
    read_index "$top" "$file"
    # Known lines are blanked, not dropped, so line numbers still match.
    LC_ALL=C awk '{ sub(/\r$/, "") } FILENAME == ARGV[1] { known[$0]; next }
      { print (($0 in known) ? "" : $0) }' "$work/index" "$path" >"$work/new"
    report "$file" "$(find_secrets "$work/new")"
  done <"$work/hits"
}

# One scan per repository, however many commits the command chains
# (a newline-separated list, not an associative array: bash 3.2 on macOS).
scanned=$'\n'
while IFS= read -r dir; do
  # A directory that does not resolve to a repository falls back to the one
  # the command runs in, rather than leaving the commit unscanned.
  top=$(safe_git -C "$dir" rev-parse --show-toplevel 2>/dev/null) \
    || top=$(safe_git rev-parse --show-toplevel 2>/dev/null) || continue
  [[ "$scanned" == *$'\n'"$top"$'\n'* ]] && continue
  scanned+="$top"$'\n'
  scan_repo "$top"
done <<< "$commit_dirs"

# This hook runs before the command, so what the command stages on its way to
# the commit is not in the index yet.
if $STAGED_ONLY; then
  :
elif printf '%s' "$input" | python3 "$HOOK_GIT" commit-files >"$work/files" 2>"$work/error"; then
  scan_working_copy <"$work/files"
else
  echo "WARNING: detect-secrets checked only the staged files: $(cat "$work/error")" >&2
fi

if $found; then
  echo "" >&2
  echo "Remove secrets and use environment variables instead." >&2
  echo "False positive? Tell the user: only they can turn this guard off (see the Octopus hooks docs)." >&2
  exit 2
fi

exit 0
