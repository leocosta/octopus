#!/usr/bin/env bash
# tests/test_git_secret_hook.sh — the git pre-commit side of detect-secrets,
# through real commits.
set -uo pipefail

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE
export GIT_CONFIG_GLOBAL=/dev/null
KEY="AKIA""ABCDEFGHIJKLMNOP"
MANAGER="$OCTOPUS_DIR/cli/lib/hooks.sh"

# new_repo <name> — a repository with one commit and the hook installed.
new_repo() {
  REPO="$WORK/$1"; mkdir -p "$REPO"; cd "$REPO" || exit 1
  git init -q; git config user.email a@example.com; git config user.name A
  echo start > readme.txt; git add .; git commit -qm start
  HOOKS_RELEASE_ROOT="$OCTOPUS_DIR" OCTOPUS_CACHE_ROOT="$WORK/none" bash "$MANAGER" install >/dev/null
}
count() { git rev-list --count HEAD; }
blocked() { ! "$@" >"$WORK/out" 2>&1 && [[ "$(count)" == 1 ]]; }

new_repo clean
echo "region = eu" > a.conf; git add a.conf
check "a clean commit goes through"             git commit -qm clean

new_repo staged
echo "id = $KEY" > a.conf; git add a.conf
check "a staged secret blocks the commit"       blocked git commit -m x
check "and names the file"                      grep -q "a.conf" "$WORK/out"
echo "id = none" > a.conf
check "removing it only from the working copy is not enough" blocked git commit -m x
git add a.conf
check "removing it from the index is"           git commit -qm x

# What the agent hook cannot parse, git still runs through this one.
new_repo spellings
echo "id = $KEY" > a.conf; git add a.conf
check "git and commit on separate lines"        blocked bash -c $'git \\\n commit -m x'
check "a commit inside a nested substitution"   blocked bash -c 'echo $(echo $(git commit -m x)) >/dev/null; false'
check "a commit made by a script"               blocked bash -c 'printf "git commit -m x" | sh'

new_repo tracked
echo "id = $KEY" > readme.txt
check "commit -a is checked"                    blocked git commit -am x
check "a pathspec is checked"                   blocked git commit -m x readme.txt
mkdir tests; echo "id = $KEY" > tests/a.conf; git checkout -q readme.txt; git add tests
check "test files stay exempt"                  git commit -qm fixture

new_repo folder
mkdir deep; echo "id = $KEY" > deep/a.conf; git add deep; cd deep || exit 1
check "a commit from a subfolder is checked"    blocked git commit -m x

new_repo tree
git worktree add -q "$WORK/other" -b other; cd "$WORK/other" || exit 1
echo "id = $KEY" > a.conf; git add a.conf
check "a linked worktree is checked"            blocked git commit -m x

new_repo off
printf 'hooks: true\ndisabledHooks:\n  - detect-secrets\n' > .octopus.yml
install() { HOOKS_RELEASE_ROOT="$OCTOPUS_DIR" OCTOPUS_CACHE_ROOT="$WORK/none" bash "$MANAGER" "$@"; }
install install > "$WORK/out"
check "disabling detect-secrets removes the git hook" test ! -e .git/hooks/pre-commit
check "and says so"                             grep -q "pre-commit *off" "$WORK/out"
check "status accepts it"                       install status
printf '#!/bin/sh\nexit 0\n' > .git/hooks/pre-commit
install install >/dev/null
check "a hook that is not ours stays"           test -e .git/hooks/pre-commit

mkdir -p "$WORK/broken/hooks/git"; cp "$OCTOPUS_DIR/hooks/git/detect-secrets.sh" "$WORK/broken/hooks/git/"
check "a broken install warns and lets the commit through" has "WARNING" bash "$WORK/broken/hooks/git/detect-secrets.sh"

summary git-secret-hook
