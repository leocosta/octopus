#!/usr/bin/env bash
# cli/lib/status-page.sh — `octopus status-page` subcommand (RM-199).
# Dispatched by octopus.sh (which sources this after shifting "status-page" off "$@").
#
# Renders a consigliere state.md (project or context) or the repo roadmap into
# one self-contained HTML page that anyone can open — no assistant, no login.
# Assistant-agnostic: the skill only narrates the change summary printed here.
#
# Write scope:
#   --project/--context → inside consigliere.workspace only (the consigliere-
#                         bootstrap write-guard, ADR-007), beside the state.md
#   --roadmap           → .octopus/status/roadmap.html (self-gitignored)

SP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SP_RENDER="$SP_DIR/status-page-render.py"
# shellcheck source=./knowledge-root.sh
source "$SP_DIR/knowledge-root.sh"
# shellcheck source=./gitignore-guard.sh
source "$SP_DIR/gitignore-guard.sh"
SP_USER_YML="${SP_USER_YML:-${XDG_CONFIG_HOME:-$HOME/.config}/octopus/.octopus.yml}"
SP_USAGE="usage: octopus status-page (--project <name> | --context <path> | --roadmap) [--out <path>] [--include-political-risk]"

# The consigliere workspace: the knowledge-root registry first ($CONSIGLIERE_WORKSPACE
# and knowledge_roots overrides, RM-106), else the `consigliere: workspace:` key the
# consigliere-bootstrap records in the user manifest.
sp_workspace() {
  local ws
  ws="$(kr_field consigliere path 2>/dev/null)"
  if [[ -n "$ws" ]]; then printf '%s' "$ws"; return; fi
  [[ -f "$SP_USER_YML" ]] || return 0
  awk '/^consigliere:/{s=1; next} /^[^[:space:]#]/{s=0}
       s && /^[[:space:]]+workspace:/{sub(/^[[:space:]]+workspace:[[:space:]]*/, ""); gsub(/["'\'']/, ""); print; exit}' "$SP_USER_YML"
}

# Write-guard: $1 (which may not exist yet) must resolve to a descendant of $2.
sp_inside() {
  python3 -I -c 'import os,sys; t,b=map(os.path.realpath,sys.argv[1:]); sys.exit(0 if t.startswith(b+os.sep) else 1)' "$1" "$2"
}

SP_MODE=""; SP_TARGET=""; SP_OUT=""; SP_PRIVATE=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) SP_MODE=project; SP_TARGET="${2:-}"; shift 2 ;;
    --context) SP_MODE=context; SP_TARGET="${2:-}"; shift 2 ;;
    --roadmap) SP_MODE=roadmap; shift ;;
    --out)     SP_OUT="${2:-}"; shift 2 ;;
    --include-political-risk) SP_PRIVATE=(--include-political-risk); shift ;;
    -h|--help) echo "$SP_USAGE" >&2; exit 0 ;;
    *) echo "Unknown status-page option: $1" >&2; echo "$SP_USAGE" >&2; exit 1 ;;
  esac
done

[[ -n "$SP_MODE" ]] || { echo "$SP_USAGE" >&2; exit 1; }
octopus_require_python || exit 1

if [[ "$SP_MODE" == roadmap ]]; then
  src="docs/roadmap.md"
  [[ -f "$src" ]] || { echo "status-page: no docs/roadmap.md in $(pwd)" >&2; exit 1; }
  if [[ -z "$SP_OUT" ]]; then
    if [[ -L .octopus || -L .octopus/status ]]; then
      echo "status-page: refusing to write through a link under .octopus/" >&2; exit 1
    fi
    mkdir -p .octopus/status; octopus_gitignore_guard ".octopus/status/" status-page
    SP_OUT=".octopus/status/roadmap.html"
  fi
  python3 -I "$SP_RENDER" --mode roadmap --in "$src" --out "$SP_OUT" || exit 1
  echo "page|-|$SP_OUT"
  exit 0
fi

ws="$(sp_workspace)"
if [[ -z "$ws" || ! -d "$ws" ]]; then
  echo "status-page: consigliere.workspace is not set — run /octopus:consigliere-bootstrap" >&2; exit 1
fi
[[ -n "$SP_TARGET" && "$SP_TARGET" != *..* ]] || { echo "status-page: invalid target '$SP_TARGET'" >&2; exit 1; }

case "$SP_MODE" in
  project) node="$ws/projects/$SP_TARGET" ;;
  context) node="$ws/contexts/$SP_TARGET" ;;
esac
src="$node/state.md"
[[ -f "$src" ]] || { echo "status-page: no state.md at $SP_MODE '$SP_TARGET' — digest a source first (/octopus:digest-source)" >&2; exit 1; }

SP_OUT="${SP_OUT:-$node/status.html}"
if ! sp_inside "$SP_OUT" "$ws"; then
  echo "status-page: refusing to write outside consigliere.workspace: $SP_OUT" >&2; exit 1
fi

python3 -I "$SP_RENDER" --mode state --in "$src" --out "$SP_OUT" "${SP_PRIVATE[@]}" || exit 1
echo "page|-|$SP_OUT"
