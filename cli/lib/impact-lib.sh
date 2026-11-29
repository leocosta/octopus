#!/usr/bin/env bash
# cli/lib/impact-lib.sh — impact report deterministic core (RM-198).
#
# What did working with coding assistants actually ship, over a window?
# Assistant-agnostic evidence first (git, then gh), session transcripts second
# (cli/lib/impact.py — metadata only). Every source that cannot be read is
# reported `unavailable:<reason>`, never as zero. Sourced by cli/lib/impact.sh.
#
# Lines: metric|<source>|<scope>|<key>|<value>  ·  status|<source>|<scope>|<state>

IM_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IM_PY="$IM_LIB_DIR/impact.py"
IM_SESSIONS_PY="${IM_SESSIONS_PY:-$IM_PY}"   # the session adapters (overridable for tests)
IM_GH="${IM_GH:-gh}"

# Co-Authored-By trailer patterns per assistant: key=ERE, matched case-insensitively.
IM_ASSISTANTS="claude=claude,codex=codex|openai,copilot=copilot,gemini=gemini,opencode=opencode"

# Window → days. Accepts week | month | quarter | <N>d | <N>.
im_days() {
  case "$1" in
    week) echo 7 ;; month) echo 30 ;; quarter) echo 90 ;;
    *d) [[ "${1%d}" =~ ^[0-9]+$ ]] && echo "${1%d}" ;;
    *)  [[ "$1" =~ ^[0-9]+$ ]] && echo "$1" ;;
  esac
}

# git evidence for one repo, in one history walk: commits, numstat lines and
# per-assistant co-authorship (a commit counts once per assistant).
#   $1 repo, $2 since (YYYY-MM-DD), $3 author
im_git() {
  local repo="$1" since="$2" author="$3" name
  name="$(basename "$(cd "$repo" && pwd)")"
  if ! git -C "$repo" rev-parse --git-dir &>/dev/null; then
    echo "status|git|$name|unavailable:not-a-repo"; return 0
  fi
  if ! git -C "$repo" rev-parse --verify -q HEAD &>/dev/null; then
    echo "status|git|$name|unavailable:no-commits"; return 0
  fi
  git -C "$repo" log --no-merges --since="$since" --author="$author" --numstat \
      --format='%x1e%H%n%(trailers:key=Co-authored-by,valueonly)' \
    | awk -v r="$name" -v spec="$IM_ASSISTANTS" '
        BEGIN { n = split(spec, pairs, ","); for (i = 1; i <= n; i++) { split(pairs[i], kv, "="); key[i] = kv[1]; pat[i] = kv[2] } }
        /^\x1e/ { commits++; delete hit; next }
        /^[0-9]+\t[0-9]+\t/ { split($0, f, "\t"); added += f[1]; deleted += f[2]; next }
        /^-\t-\t/ { next }   # binary file: no line counts, and never a trailer
        NF { line = tolower($0); for (i = 1; i <= n; i++) if (!(i in hit) && line ~ pat[i]) { hit[i] = 1; co[i]++ } }
        END {
          printf "metric|git|%s|commits|%d\n", r, commits
          printf "metric|git|%s|lines_added|%d\nmetric|git|%s|lines_deleted|%d\n", r, added, r, deleted
          for (i = 1; i <= n; i++) if (co[i]) printf "metric|git|%s|assisted:%s|%d\n", r, key[i], co[i]
        }'
  echo "status|git|$name|ok"
}

# Is gh usable? Checked once per run (auth is per host, not per repo).
im_gh_ready() {
  if [[ -z "${IM_GH_READY:-}" ]]; then
    IM_GH_READY=no
    command -v "$IM_GH" &>/dev/null && "$IM_GH" auth status &>/dev/null && IM_GH_READY=yes
  fi
  [[ "$IM_GH_READY" == yes ]]
}

# Count PRs matching a search in the current repo. $1 state, $2 search, $3… extra flags.
im_count() { "$IM_GH" pr list --state "$1" --limit 500 --search "$2" "${@:3}" --json number --jq length 2>/dev/null; }

# gh evidence for one repo: PRs opened/merged by you and reviews you gave.
# Each query stands alone: a failed one is reported unavailable and its metric
# left out — never folded into a zero next to an `ok`.
im_gh() {
  local repo="$1" since="$2" name key state search who n flags failed=()
  name="$(basename "$(cd "$repo" && pwd)")"
  im_gh_ready || { echo "status|gh|$name|unavailable:gh"; return 0; }
  while IFS='|' read -r key state search who; do
    flags=(); [[ -n "$who" ]] && flags=(--author "$who")
    if n="$(cd "$repo" && im_count "$state" "${search//SINCE/$since}" "${flags[@]}" </dev/null)" && [[ "$n" =~ ^[0-9]+$ ]]; then
      echo "metric|gh|$name|$key|$n"
    else
      failed+=("$key")
    fi
  done <<'Q'
prs_opened|all|created:>=SINCE|@me
prs_merged|merged|merged:>=SINCE|@me
reviews|all|reviewed-by:@me -author:@me updated:>=SINCE|
Q
  if [[ ${#failed[@]} -eq 0 ]]; then
    echo "status|gh|$name|ok"
  else
    echo "status|gh|$name|unavailable:gh-query:$(IFS=,; echo "${failed[*]}")"
  fi
}

# Entry: IM_WINDOW, IM_REPOS (array), IM_AUTHOR, IM_PROJECT, IM_OUT_DIR, IM_NO_SESSIONS.
im_run() {
  local days since since_epoch author repo stream to
  days="$(im_days "${IM_WINDOW:-30d}")"
  [[ -n "$days" ]] || { echo "impact: invalid --since '${IM_WINDOW}' (week, month, quarter, <N>d)" >&2; return 1; }
  since="$(date -u -d "$days days ago" +%Y-%m-%d)"; to="$(date -u +%Y-%m-%d)"
  since_epoch="$(date -u -d "$since" +%s)"
  author="${IM_AUTHOR:-$(git config user.email 2>/dev/null)}"
  [[ -n "$author" ]] || { echo "impact: no author — set git user.email or pass --author" >&2; return 1; }
  [[ ${#IM_REPOS[@]} -eq 0 ]] && IM_REPOS=("$PWD")

  # The transcript scan is the slow part: run it alongside the repo walks.
  local sessions_out="" sessions_pid=""
  if [[ "${IM_NO_SESSIONS:-0}" != 1 ]]; then
    sessions_out="$(mktemp)"
    python3 -I "$IM_SESSIONS_PY" sessions --since "$since_epoch" --project "${IM_PROJECT:-}" >"$sessions_out" &
    sessions_pid=$!
  fi
  stream="$(for repo in "${IM_REPOS[@]}"; do im_git "$repo" "$since" "$author"; im_gh "$repo" "$since"; done)"
  if [[ -n "$sessions_out" ]]; then
    if wait "$sessions_pid"; then
      stream+=$'\n'"$(cat "$sessions_out")"
    else
      stream+=$'\n'"status|sessions|*|unavailable:adapter-error"
    fi
    rm -f "$sessions_out"
  fi
  printf '%s\n' "$stream"
  printf '%s\n' "$stream" | python3 -I "$IM_PY" render \
    --out-dir "${IM_OUT_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/impact}" \
    --from "$since" --to "$to" --who "$author"
}
