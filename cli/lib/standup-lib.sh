#!/usr/bin/env bash
# cli/lib/standup-lib.sh — standup digest deterministic core (RM-197).
#
# Pure git + gh (optional). Works in any repo and from any coding assistant:
# the skill only narrates what this core emits. Sourced by cli/lib/standup.sh.
#
# Findings are emitted one per line: section|actor|ref|detail
#   section ∈ { done, in-progress, awaiting-review, blocked, status }
#   status lines carry `ok` or `unavailable:<reason>` — absence of evidence is
#   never reported as an empty section (same rule as gs_status, RM-184).

# Watermark — per repo+actor "since the last standup", user-scoped (never the repo).
SU_STATE_DIR="${SU_STATE_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/standup-state}"
SU_DEFAULT_WINDOW="${SU_DEFAULT_WINDOW:-1 day}"
SU_GH="${SU_GH:-gh}"

su_key() { printf '%s|%s' "$1" "$2" | cksum | awk '{print $1}'; }
su_watermark_get() { local f="$SU_STATE_DIR/$1"; if [[ -f "$f" ]]; then cat "$f"; else echo 0; fi; }
su_watermark_set() { mkdir -p "$SU_STATE_DIR"; printf '%s\n' "$2" >"$SU_STATE_DIR/$1"; }

# Resolve the "since" epoch: explicit --since window, else watermark, else the default window.
#   $1 — watermark key
su_since() {
  local wm
  if [[ -n "${SU_SINCE:-}" ]]; then date -d "$SU_SINCE ago" +%s; return; fi   # validated by standup.sh
  wm="$(su_watermark_get "$1")"
  if [[ "$wm" -gt 0 ]]; then echo "$wm"; return; fi
  date -d "$SU_DEFAULT_WINDOW ago" +%s
}

su_iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }

# Commits in the window. $1 repo, $2 since-epoch, $3 author ("" = everyone), $4 repo name.
su_commits() {
  local repo="$1" since="$2" author="$3" name="$4"
  local args=(log --no-merges --since="$(su_iso "$since")" --format='%h%x1f%ae%x1f%s')
  [[ -n "$author" ]] && args+=(--author="$author")
  git -C "$repo" "${args[@]}" 2>/dev/null \
    | awk -F'\x1f' -v r="$name" '{ gsub(/\|/, "/", $3); printf "done|%s|%s@%s|%s\n", $2, r, $1, $3 }'
}

# Local branches with commits in the window that are not merged into HEAD —
# the gh-less signal for "in progress".
su_branches() {
  local repo="$1" since="$2" author="$3" name="$4"
  git -C "$repo" for-each-ref --no-merged=HEAD --format='%(refname:short)%1f%(committerdate:unix)%1f%(authoremail)' refs/heads 2>/dev/null \
    | awk -F'\x1f' -v r="$name" -v s="$since" -v a="$author" '
        { email = $3; gsub(/[<>]/, "", email) }
        $2 >= s && (a == "" || index(email, a)) { printf "in-progress|%s|%s:%s|branch with unmerged commits\n", email, r, $1 }'
}

# Is gh usable? Checked once per run (auth is per host, not per repo).
su_gh_ready() {
  if [[ -z "${SU_GH_READY:-}" ]]; then
    SU_GH_READY=no
    command -v "$SU_GH" &>/dev/null && "$SU_GH" auth status &>/dev/null && SU_GH_READY=yes
  fi
  [[ "$SU_GH_READY" == yes ]]
}

# Open PRs (classified) + PRs merged in the window, via gh.
# Returns 1 when gh is not usable (not installed / not authenticated), 2 when a query failed.
#   $1 repo, $2 since-epoch, $3 gh login ("" = everyone, "@me" = the gh user), $4 repo name
su_prs() {
  local repo="$1" since="$2" login="$3" name="$4" filter=() day
  su_gh_ready || return 1
  local out
  [[ -n "$login" ]] && filter=(--author "$login")
  day="$(date -u -d "@$since" +%Y-%m-%d)"
  # Each query is checked on its own: in `{ A; B; }` only B's status survives.
  out="$(
    ( cd "$repo" && "$SU_GH" pr list --state open --limit 100 "${filter[@]}" \
        --json number,title,author,isDraft,reviewDecision,statusCheckRollup \
        --jq '.[] | ([.statusCheckRollup[]? | select((.conclusion // .state) == "FAILURE" or (.conclusion // .state) == "ERROR")] | length > 0) as $failing
              | (.reviewDecision == "CHANGES_REQUESTED") as $changes
              | [ (if $failing or $changes then "blocked" elif .isDraft then "in-progress" else "awaiting-review" end),
                  .author.login, "#\(.number)",
                  (.title + (if $changes then " (changes requested)" elif $failing then " (failing checks)" else "" end)) ]
              | join("|")' ) || exit 2
    ( cd "$repo" && "$SU_GH" pr list --state merged --limit 100 "${filter[@]}" --search "merged:>=$day" \
        --json number,title,author --jq '.[] | ["done", .author.login, "#\(.number)", (.title + " (merged)")] | join("|")' ) || exit 2
  )" || return 2
  [[ -n "$out" ]] && awk -F'|' -v r="$name" 'BEGIN{OFS="|"} { $3 = r $3; print }' <<<"$out"
  return 0
}

# Roadmap items explicitly marked blocked (`- **Status:** blocked`).
su_roadmap_blocked() {
  local file="$1/docs/roadmap.md"
  [[ -f "$file" ]] || return 0
  awk -v r="$2" '
    /^### RM-[0-9]+ — / { id = $2; title = $0; sub(/^### RM-[0-9]+ — /, "", title); next }
    /^- \*\*Status:\*\* *blocked/ && id != "" { gsub(/\|/, "/", title); printf "blocked|roadmap|%s:%s|%s\n", r, id, title; id = "" }
  ' "$file"
}

# One repo: findings, then a status line.
#   $1 repo, $2 git author ("" = team), $3 gh login ("" = team, "-" = unknown)
su_repo() {
  local repo="$1" author="$2" login="$3" name key since prs=ok
  name="$(basename "$repo")"
  if ! git -C "$repo" rev-parse --git-dir &>/dev/null; then
    echo "status|-|$name|unavailable:not-a-repo"; return 0
  fi
  if ! git -C "$repo" rev-parse --verify -q HEAD &>/dev/null; then
    echo "status|-|$name|unavailable:no-commits"; return 0
  fi
  key="$(su_key "$(cd "$repo" && pwd)" "${author:-team}")"
  since="$(su_since "$key")"
  su_commits "$repo" "$since" "$author" "$name"
  su_branches "$repo" "$since" "$author" "$name"
  if [[ "$login" == "-" ]]; then
    prs="unavailable:gh-login (pass --login to include PRs)"
  else
    local rc=0
    su_prs "$repo" "$since" "$login" "$name" || rc=$?   # under set -e: capture, don't abort
    case $rc in
      1) prs="unavailable:gh" ;;
      2) prs="unavailable:gh-query" ;;
    esac
  fi
  echo "status|-|$name|$prs"
  su_roadmap_blocked "$repo" "$name"
  # The default (watermark-driven) run advances the watermark — except after a
  # failed PR query, so those PRs stay in the next run's window. A PR source that
  # is not configured at all (no gh, no --login) does not hold it: it would never
  # catch up, and the window would be stuck on the first-run default.
  [[ -z "${SU_SINCE:-}" && "$prs" != unavailable:gh-query ]] && su_watermark_set "$key" "$(date +%s)"
  return 0
}

# Entry: SU_REPOS (array), SU_AUTHOR, SU_LOGIN, SU_TEAM.
#   default       → you: git user.email + the gh user (@me)
#   --author X    → git author X; PRs only with --login (email ≠ GitHub login)
#   --team        → everyone
su_run() {
  local author="" login="" repo
  if [[ "${SU_TEAM:-0}" != 1 ]]; then
    if [[ -n "${SU_AUTHOR:-}" ]]; then
      author="$SU_AUTHOR"; login="${SU_LOGIN:--}"
    else
      author="$(git config user.email 2>/dev/null)"; login="${SU_LOGIN:-@me}"
    fi
  fi
  [[ ${#SU_REPOS[@]} -eq 0 ]] && SU_REPOS=("$PWD")
  for repo in "${SU_REPOS[@]}"; do su_repo "$repo" "$author" "$login"; done
}
