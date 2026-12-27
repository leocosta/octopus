#!/usr/bin/env bash
# hooks/git/detect-secrets.sh
# Blocking pre-commit hook: refuses a commit whose staged files hold a secret.
#
# The agent hook of the same name reads the command an agent is about to run, so
# it cannot see a commit made by hand, by another tool, or spelled in a way it
# does not parse. Git runs this one for every commit, whoever makes it. Patterns
# and exemptions come from that hook, so the two never disagree.
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD="$HOOK_DIR/../pre-tool-use/detect-secrets.sh"

# A broken install must not stop every commit, but it must not be silent either.
if [[ ! -f "$GUARD" ]]; then
  echo "WARNING: detect-secrets did not check this commit: $GUARD not found." >&2
  exit 0
fi
exec bash "$GUARD" --staged
