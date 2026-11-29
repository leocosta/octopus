#!/usr/bin/env bash
# cli/lib/gitignore-guard.sh — shared "keep local output out of git" helper.
#
# Sourced by the commands that write per-repo artifacts under .octopus/
# (audit-cache, review-session, status-page). Appends the entry to the repo's
# .gitignore once; warns but never aborts — a read-only checkout must not stop
# the command that produced the output.

# octopus_gitignore_guard <entry> <tag>
octopus_gitignore_guard() {
  local ignore=".gitignore" entry="$1" tag="$2"
  [[ -f "$ignore" ]] && grep -qF "$entry" "$ignore" && return 0
  printf '%s\n' "$entry" >> "$ignore" 2>/dev/null || \
    echo "$tag: could not write $ignore — add '$entry' manually" >&2
  return 0
}
