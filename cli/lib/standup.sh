#!/usr/bin/env bash
# cli/lib/standup.sh — `octopus standup` subcommand (RM-197).
# Dispatched by octopus.sh (which sources this after shifting "standup" off "$@").
# Done / in progress / awaiting review / blocked since the last standup.

SU_CLI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./standup-lib.sh
source "$SU_CLI_DIR/standup-lib.sh"

SU_USAGE="usage: octopus standup [--author <email|name>] [--login <gh-login>] [--team] [--since <window>] [--repo <path>]..."
SU_REPOS=(); SU_AUTHOR=""; SU_LOGIN=""; SU_TEAM=0; SU_SINCE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --author) SU_AUTHOR="${2:-}"; shift 2 ;;
    --login)  SU_LOGIN="${2:-}"; shift 2 ;;
    --team)   SU_TEAM=1; shift ;;
    --since)  SU_SINCE="${2:-}"; shift 2 ;;
    --repo)   SU_REPOS+=("${2:-}"); shift 2 ;;
    -h|--help) echo "$SU_USAGE" >&2; exit 0 ;;
    *) echo "Unknown standup option: $1" >&2; echo "$SU_USAGE" >&2; exit 1 ;;
  esac
done

if [[ -n "$SU_SINCE" ]] && ! date -d "$SU_SINCE ago" +%s &>/dev/null; then
  echo "Invalid --since window: $SU_SINCE (e.g. \"3 days\", \"12 hours\")" >&2; exit 1
fi

su_run
