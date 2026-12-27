#!/usr/bin/env bash
# cli/lib/investigate.sh — `octopus investigate` subcommand.
# Dispatched by octopus.sh (which sources this after shifting "investigate" off "$@").
#
# Exported logs → a diagnosis: was this behaviour an attack? No network, no model:
# the skill only adds hypotheses on top of the findings written here.
#
# Layout, private to the user and never inside the repo:
#   <base>/<repo>-<path checksum>/<YYYY-MM-DD>-<slug>/
#     report.html [report-internal.html] origins.json findings.json identities.json [hypotheses.json]

IV_CLI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# in_root, in_slug: the same per-repo private store the incident records use.
# shellcheck source=./incident-lib.sh
source "$IV_CLI_DIR/incident-lib.sh"
IV_BASE="${IV_BASE:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/investigations}"
# Location databases (*.mmdb) left here are used on every run.
IV_GEO_DIR="${IV_GEO_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/geo}"
IV_PY="$IV_CLI_DIR/investigate.py"
umask 077

IV_USAGE='usage: octopus investigate run <file>... [--from <time>] [--to <time>] [--baseline <file>]...
                                [--map <identity>=<field>]... [--title "<text>"]
                                [--geo <file.mmdb>]... [--with-addresses] [--logins]
                                [--timezone <zone>] [--date-order dmy|mdy]
       octopus investigate render [--id <id>] [--with-addresses]
       octopus investigate reveal <pseudonym> [--id <id>]
       octopus investigate list
Reads exports from Loki, Axiom or Datadog, and CSV, Excel (.xlsx), JSON lines, logfmt or
access logs from anywhere, also compressed with gzip.'

iv_usage() { echo "$IV_USAGE" >&2; }

iv_root() { IN_PRIVATE=1 IN_PRIVATE_BASE="$IV_BASE" in_root; }

# The store must resolve inside its base: a link on the path is refused.
iv_guard_root() {
  python3 -I -c 'import os,sys; r,b=map(os.path.realpath,sys.argv[1:]); sys.exit(0 if r.startswith(b+os.sep) else 1)' "$1" "$IV_BASE" \
    || { echo "investigate: refusing to use $1 — it resolves outside $IV_BASE" >&2; return 1; }
}

# iv_dir <id> — that investigation, or the latest one.
iv_dir() {
  local root d latest=""
  root="$(iv_root)"; iv_guard_root "$root" || return 1
  if [[ -n "$1" ]]; then
    [[ "$1" != */* && "$1" != *..* && ! -L "$root/$1" && -f "$root/$1/findings.json" ]] && { printf '%s' "$root/$1"; return 0; }
    echo "investigate: no investigation '$1' under $root" >&2; return 1
  fi
  for d in "$root"/*/; do
    d="${d%/}"
    [[ -f "$d/findings.json" && ! -L "$d" ]] || continue
    [[ -z "$latest" || "$d/findings.json" -nt "$latest/findings.json" ]] && latest="$d"
  done
  [[ -n "$latest" ]] || { echo "investigate: nothing here yet — start with 'octopus investigate run'" >&2; return 1; }
  printf '%s' "$latest"
}

# iv_render <dir> [internal] — the shareable report, and the one with real addresses.
iv_render() {
  local dir="$1" extra=()
  python3 -I "$IV_PY" check "$dir" || return 1
  [[ -f "$dir/hypotheses.json" ]] && extra=(--hypotheses "$dir/hypotheses.json")
  python3 -I "$IV_CLI_DIR/status-page-render.py" --mode investigation --in "$dir/findings.json" \
    --out "$dir/report.html" ${extra[@]+"${extra[@]}"} >/dev/null || return 1
  echo "page|-|$dir/report.html"
  # Once asked for, the internal report follows the other one.
  [[ "${2:-}" == internal || -f "$dir/report-internal.html" ]] || return 0
  [[ -f "$dir/origins.json" ]] || { echo "investigate: this investigation is from an older version — run it again to see the addresses" >&2; return 1; }
  python3 -I "$IV_CLI_DIR/status-page-render.py" --mode investigation --in "$dir/findings.json" --origins "$dir/origins.json" \
    --out "$dir/report-internal.html" ${extra[@]+"${extra[@]}"} >/dev/null || return 1
  echo "internal|-|$dir/report-internal.html"
}

iv_run() {
  local root title="Log investigation" pass=() base id n=2 internal="" file
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --with-addresses) internal=internal; shift ;;
      --logins) pass+=(--logins); shift ;;
      --from|--to|--baseline|--map|--title|--geo|--timezone|--date-order)
        [[ $# -ge 2 ]] || { echo "investigate: $1 needs a value" >&2; return 1; }
        [[ "$1" == --title ]] && title="$(in_clean "$2")"
        [[ "$1" == --title ]] || pass+=("$1=$2")
        shift 2 ;;
      -*) echo "Unknown investigate option: $1" >&2; iv_usage; return 1 ;;
      *)  IV_FILES+=("$1"); shift ;;
    esac
  done
  [[ ${#IV_FILES[@]} -gt 0 ]] || { iv_usage; return 1; }
  for file in "$IV_GEO_DIR"/*.mmdb; do
    [[ -f "$file" ]] && pass+=("--geo=$file")
  done
  root="$(iv_root)"
  base="$(date -u +%Y-%m-%d)-$(in_slug "$title")"; base="${base%-}"; id="$base"
  iv_guard_root "$root" || return 1
  mkdir -p "$root"
  while [[ -e "$root/$id" || -L "$root/$id" ]]; do id="$base-$n"; n=$((n + 1)); done
  python3 -I "$IV_PY" run --out "$root/$id" --title "$title" --config "$(in_toplevel)/.octopus.yml" \
    ${pass[@]+"${pass[@]}"} -- "${IV_FILES[@]}" || return 1
  echo "investigation|$id|$root/$id"
  iv_render "$root/$id" "$internal"
}

iv_list() {
  local root d
  root="$(iv_root)"; iv_guard_root "$root" || return 1
  for d in "$root"/*/; do
    [[ -f "$d/findings.json" && ! -L "${d%/}" ]] || continue
    python3 -I -c 'import json,sys; f=json.load(open(sys.argv[1],encoding="utf-8")); print("|".join([sys.argv[2],f["verdict"],f["confidence"],f["title"]]))' \
      "$d/findings.json" "$(basename "$d")"
  done
}

IV_FILES=()
sub="${1:-}"; shift 2>/dev/null || true
case "$sub" in
  -h|--help) iv_usage; exit 0 ;;
  "") iv_usage; exit 1 ;;
esac
octopus_require_python || exit 1

if [[ "$sub" == run ]]; then
  [[ "${1:-}" == -h || "${1:-}" == --help ]] && { iv_usage; exit 0; }
  iv_run "$@"; exit $?
fi

IV_ID=""; IV_NAME=""; IV_INTERNAL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --id) IV_ID="${2:-}"; shift; shift 2>/dev/null || true ;;
    --with-addresses) IV_INTERNAL=internal; shift ;;
    -*) echo "Unknown investigate option: $1" >&2; iv_usage; exit 1 ;;
    *) IV_NAME="$1"; shift ;;
  esac
done
case "$sub" in
  render) dir="$(iv_dir "$IV_ID")" && iv_render "$dir" "$IV_INTERNAL" ;;
  reveal)
    [[ -n "$IV_NAME" ]] || { iv_usage; exit 1; }
    dir="$(iv_dir "$IV_ID")" && python3 -I "$IV_PY" reveal "$dir" "$IV_NAME" ;;
  list) iv_list ;;
  *) echo "Unknown investigate subcommand: $sub" >&2; iv_usage; exit 1 ;;
esac
