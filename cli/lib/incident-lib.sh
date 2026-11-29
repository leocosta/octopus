#!/usr/bin/env bash
# cli/lib/incident-lib.sh — incident record deterministic core (RM-196).
#
# The core owns the facts that must not drift: ids, UTC timestamps, severity,
# status transitions and the append-only timeline. The skill reasons on top
# (triage, comms, the blameless postmortem). Sourced by cli/lib/incident.sh.
#
# Layout (one directory per incident):
#   <root>/<YYYY-MM-DD>-<slug>/meta.yml      one `key: value` per line
#   <root>/<YYYY-MM-DD>-<slug>/timeline.md   append-only, newest last
#   <root>/<YYYY-MM-DD>-<slug>/postmortem.md from templates/postmortem.md
#
# Roots: docs/incidents/ in the repo (team learning, tracked), or with
# --private a user-scoped root that never lands in a repo.

IN_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IN_TEMPLATE="${IN_TEMPLATE:-$IN_LIB_DIR/../../skills/incident-response/templates/postmortem.md}"
IN_PRIVATE_BASE="${IN_PRIVATE_BASE:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/incidents}"
IN_STATUSES="open mitigated monitoring resolved"

in_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

in_slug() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '-' | sed 's/^-*//; s/-*$//' | cut -c1-50 | sed 's/-*$//'
}

# One line, no pipes (they are our field separator in `list`).
in_clean() { printf '%s' "$1" | tr '\n\r|' '  /' | sed 's/^ *//; s/ *$//'; }

in_toplevel() { git rev-parse --show-toplevel 2>/dev/null || pwd; }

# Root for this repo, the same from any subdirectory: <toplevel>/docs/incidents,
# or with --private a user-scoped store keyed by repo name + path checksum (two
# repos named `api` must not share one store).
in_root() {
  local top; top="$(in_toplevel)"
  if [[ "${IN_PRIVATE:-0}" == 1 ]]; then
    printf '%s/%s-%s' "$IN_PRIVATE_BASE" "$(basename "$top")" "$(printf '%s' "$top" | cksum | awk '{print $1}')"
  else
    printf '%s/%s' "$top" "${IN_REPO_ROOT:-docs/incidents}"
  fi
}

# Incident dirs under the root, newest first (glob, safe with spaces in the root).
in_dirs() {
  local d all=()
  for d in "$1"/*/; do [[ -f "$d/meta.yml" ]] && all+=("${d%/}"); done
  [[ ${#all[@]} -gt 0 ]] && printf '%s\n' "${all[@]}" | sort -r
  return 0
}

# Free-text values are written double-quoted so meta.yml stays valid YAML.
in_q() { local v; v="$(in_clean "$1")"; v="${v//\\/\\\\}"; printf '"%s"' "${v//\"/\\\"}"; }

in_meta_get() {
  awk -v k="$2" -F': ' '$1==k {
    sub(/^[^:]*: /, "")
    if ($0 ~ /^".*"$/) { $0 = substr($0, 2, length($0) - 2); gsub(/\\"/, "\""); gsub(/\\\\/, "\\") }
    print; exit }' "$1/meta.yml"
}
in_meta_set() {
  local dir="$1" key="$2" val="$3" tmp
  tmp="$(mktemp)"
  awk -v k="$key" -v v="$val" -F': ' 'BEGIN{done=0} $1==k {print k ": " v; done=1; next} {print} END{if(!done) print k ": " v}' \
    "$dir/meta.yml" >"$tmp" && mv "$tmp" "$dir/meta.yml"
}

# The incidents root must resolve inside the repo (or the private base with
# --private): a link anywhere on the path — docs/, docs/incidents/ — is refused.
in_guard_root() {
  local root base
  root="$(in_root)"
  if [[ "${IN_PRIVATE:-0}" == 1 ]]; then base="$IN_PRIVATE_BASE"; else base="$(in_toplevel)"; fi
  python3 -I -c 'import os,sys; r,b=map(os.path.realpath,sys.argv[1:]); sys.exit(0 if r.startswith(b+os.sep) else 1)' "$root" "$base" \
    || { echo "incident: refusing to use $root — it resolves outside $base" >&2; return 1; }
}

# Refuse an incident whose directory or record files are links: the record lives
# in a tracked tree, and every write below must stay inside it.
in_guard_record() {
  local dir="$1" f
  for f in "$dir" "$dir/meta.yml" "$dir/timeline.md" "$dir/postmortem.md"; do
    [[ -L "$f" ]] && { echo "incident: refusing to write through a link: $f" >&2; return 1; }
  done
  return 0
}

# Refuse to touch a resolved incident (updates and closes need an open one).
in_guard_open() {
  [[ "$(in_meta_get "$1" status)" != resolved ]] && return 0
  echo "incident: $(basename "$1") is already resolved; open a new one" >&2; return 1
}

in_append() { printf -- '- %s — %s\n' "$(in_now)" "$(in_clean "$2")" >>"$1/timeline.md"; }

# Resolve an incident dir: explicit id, else the most recent non-resolved one
# (or, with $2=any, the most recent of any status — a postmortem follows a close).
in_resolve() {
  local root id="${1:-}" any="${2:-}" d
  in_guard_root || return 1
  root="$(in_root)"
  if [[ -n "$id" ]]; then
    [[ "$id" != */* && "$id" != *..* && -d "$root/$id" ]] && in_guard_record "$root/$id" && { printf '%s' "$root/$id"; return 0; }
    echo "incident: no incident '$id' under $root" >&2; return 1
  fi
  while IFS= read -r d; do
    [[ -n "$any" || "$(in_meta_get "$d" status)" != resolved ]] && { in_guard_record "$d" || return 1; printf '%s' "$d"; return 0; }
  done < <(in_dirs "$root")
  echo "incident: no $([[ -n "$any" ]] || echo "open ")incident under $root (pass --id)" >&2; return 1
}

in_new() {
  local title sev="$2" root slug base id dir n=2
  title="$(in_clean "$1")"
  [[ -n "$title" ]] || { echo "incident: a title is required" >&2; return 1; }
  [[ "$sev" =~ ^SEV[1-4]$ ]] || { echo "incident: --sev must be SEV1, SEV2, SEV3 or SEV4" >&2; return 1; }
  root="$(in_root)"; slug="$(in_slug "$title")"; base="$(date -u +%Y-%m-%d)-${slug:-incident}"; id="$base"
  while [[ -e "$root/$id" ]]; do id="$base-$n"; n=$((n + 1)); done
  dir="$root/$id"
  in_guard_root || return 1
  mkdir -p "$dir"
  {
    echo "id: $id"
    echo "title: $(in_q "$title")"
    echo "severity: $sev"
    echo "status: open"
    echo "opened: $(in_now)"
    echo "resolved: null"
    echo "commander: $(in_q "${IN_IC:-unassigned}")"
    echo "comms: $(in_q "${IN_COMMS:-unassigned}")"
  } >"$dir/meta.yml"
  printf '# Timeline — %s\n\n> Append-only, UTC, newest last. Written by `octopus incident`.\n\n' "$title" >"$dir/timeline.md"
  in_append "$dir" "Opened as $sev: $title"
  echo "incident|$id|$dir"
}

in_update() {
  local dir note="$2" status="${3:-}"
  dir="$(in_resolve "$1")" && in_guard_open "$dir" || return 1
  if [[ -n "$status" ]]; then
    [[ " $IN_STATUSES " == *" $status "* && "$status" != resolved ]] \
      || { echo "incident: --status must be one of: open mitigated monitoring (use 'close' to resolve)" >&2; return 1; }
    in_meta_set "$dir" status "$status"
    note="[$status] $note"
  fi
  [[ -n "$(in_clean "$note")" ]] || { echo "incident: an update note is required" >&2; return 1; }
  in_append "$dir" "$note"
  echo "updated|$(basename "$dir")|$dir/timeline.md"
}

in_close() {
  local dir
  dir="$(in_resolve "$1")" && in_guard_open "$dir" || return 1
  in_meta_set "$dir" status resolved
  in_meta_set "$dir" resolved "$(in_now)"
  in_append "$dir" "Resolved${2:+: $2}"
  echo "resolved|$(basename "$dir")|$dir"
}

in_duration() {
  local a b s
  [[ "$2" == null || -z "$2" ]] && { echo "ongoing"; return; }
  a="$(date -u -d "$1" +%s 2>/dev/null)"; b="$(date -u -d "$2" +%s 2>/dev/null)"
  [[ -n "$a" && -n "$b" ]] || { echo "unknown"; return; }
  s=$((b - a)); printf '%dh %02dm\n' $((s / 3600)) $(((s % 3600) / 60))
}

# Scaffold postmortem.md with the facts filled from meta + timeline. Never overwrites.
in_postmortem() {
  local dir pm opened resolved
  dir="$(in_resolve "$1" any)" || return 1
  pm="$dir/postmortem.md"
  [[ -f "$pm" ]] && { echo "postmortem|$(basename "$dir")|$pm|exists"; return 0; }
  [[ -f "$IN_TEMPLATE" ]] || { echo "incident: postmortem template missing: $IN_TEMPLATE" >&2; return 1; }
  opened="$(in_meta_get "$dir" opened)"; resolved="$(in_meta_get "$dir" resolved)"
  # Values travel as argv, never interpolated into code: titles are free text.
  python3 -I -c '
import sys
src, dst, timeline, *pairs = sys.argv[1:]
text = open(src, encoding="utf-8").read()
body = open(timeline, encoding="utf-8").read()
text = text.replace("{{TIMELINE}}", "\n".join(l for l in body.splitlines() if l.startswith("- ")))
for key, value in zip(pairs[::2], pairs[1::2]):
    text = text.replace("{{" + key + "}}", value)
import os
fd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o644)
with os.fdopen(fd, "w", encoding="utf-8") as fh:
    fh.write(text)
' "$IN_TEMPLATE" "$pm" "$dir/timeline.md" \
    TITLE "$(in_meta_get "$dir" title)" ID "$(basename "$dir")" SEV "$(in_meta_get "$dir" severity)" \
    OPENED "$opened" RESOLVED "$resolved" DURATION "$(in_duration "$opened" "$resolved")" \
    IC "$(in_meta_get "$dir" commander)" || return 1
  echo "postmortem|$(basename "$dir")|$pm|created"
}

in_list() {
  local root d st
  root="$(in_root)"
  while IFS= read -r d; do
    st="$(in_meta_get "$d" status)"
    [[ "${IN_ALL:-0}" != 1 && "$st" == resolved ]] && continue
    printf '%s|%s|%s|%s|%s\n' "$(basename "$d")" "$(in_meta_get "$d" severity)" "$st" "$(in_meta_get "$d" opened)" "$(in_meta_get "$d" title)"
  done < <(in_dirs "$root")
}
