#!/usr/bin/env bash
source "${BASH_SOURCE[0]%/*}/../../cli/lib/python.sh" 2>/dev/null || true
# Detect hardcoded secrets before git commit
# Scans the staged files of the repository each `git commit` runs in — after
# `cd`, `git -C <dir>`, `&&` chains — as parsed by cli/lib/hook_git.py (#249).
# Exit 2 = block the tool use

set -euo pipefail

HOOK_GIT="${BASH_SOURCE[0]%/*}/../../cli/lib/hook_git.py"
input=$(cat)

# Fail open — blocking every Bash call on a machine without Python would make
# it unusable — but never silently: a quiet no-op guard is how #245 hid.
if [[ -n "${OCTOPUS_PYTHON_MISSING:-}" ]]; then
  echo "WARNING: detect-secrets disabled: no Python 3 to parse the command." >&2
  exit 0
fi

rc=0
commit_dirs=$(printf '%s' "$input" | python3 "$HOOK_GIT" commit-dirs 2>&1) || rc=$?
if [[ $rc -ne 0 ]]; then
  echo "WARNING: detect-secrets could not check this command: ${commit_dirs:-exit $rc}" >&2
  exit 0
fi
commit_dirs=${commit_dirs//$'\r'/}    # a native Windows Python may still emit CRLF
[[ -z "$commit_dirs" ]] && exit 0

# Secret patterns to detect
patterns=(
  'sk-[a-zA-Z0-9]{20,}'                          # OpenAI API keys
  'ghp_[a-zA-Z0-9]{36}'                           # GitHub personal access tokens
  'gho_[a-zA-Z0-9]{36}'                            # GitHub OAuth tokens
  'github_pat_[a-zA-Z0-9_]{82}'                    # GitHub fine-grained tokens
  'xoxb-[0-9]{10,}-[0-9]{10,}-[a-zA-Z0-9]{24}'   # Slack bot tokens
  'xoxp-[0-9]{10,}-[0-9]{10,}-[a-zA-Z0-9]{24}'   # Slack user tokens
  'AKIA[0-9A-Z]{16}'                               # AWS access key IDs
  'eyJ[a-zA-Z0-9_-]{20,}\.[a-zA-Z0-9_-]{20,}\.'  # JWT tokens
  'sk_live_[a-zA-Z0-9]{24,}'                       # Stripe live keys
  'rk_live_[a-zA-Z0-9]{24,}'                       # Stripe restricted keys
  'SG\.[a-zA-Z0-9_-]{22}\.[a-zA-Z0-9_-]{43}'     # SendGrid API keys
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
    grep -nP "$pattern" "$1" 2>/dev/null || true
  done
}

blob="$(mktemp)"
trap 'rm -f "$blob"' EXIT

found=false
# scan_repo <toplevel> — check the files staged in that repository.
scan_repo() {
  local top="$1" file ext matches
  while IFS= read -r -d '' file; do
    # Skip binary files and known safe files
    ext="${file##*.}"
    case "$ext" in
      png|jpg|jpeg|gif|ico|svg|woff|woff2|ttf|eot|lock|sum) continue ;;
    esac
    case "$file" in
      *.example|*.template|*.md) continue ;;
    esac
    is_test_path "$file" && continue

    # What gets committed is the index, so read the staged blob (cat-file, not
    # show: no textconv or filter from the repo's config). The working copy is
    # checked too when it differs: `git commit -a` or a pathspec commits it.
    matches=""
    if safe_git -C "$top" cat-file blob ":0:$file" >"$blob" 2>/dev/null; then
      matches=$(find_secrets "$blob")
    fi
    if [[ -z "$matches" && -f "$top/$file" ]] && ! cmp -s "$blob" "$top/$file"; then
      matches=$(find_secrets "$top/$file")
    fi
    if [[ -n "$matches" ]]; then
      echo "BLOCKED: Potential secret detected in $file:" >&2
      head -3 <<<"$matches" | sed 's/^/  /' >&2
      found=true
    fi
  done < <(safe_git -C "$top" diff --cached --name-only -z --diff-filter=ACM 2>/dev/null)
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

if $found; then
  echo "" >&2
  echo "Remove secrets and use environment variables instead." >&2
  echo "False positive? Tell the user: only they can turn this guard off (see the Octopus hooks docs)." >&2
  exit 2
fi

exit 0
