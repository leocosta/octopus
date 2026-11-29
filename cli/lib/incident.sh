#!/usr/bin/env bash
# cli/lib/incident.sh — `octopus incident` subcommand (RM-196).
# Dispatched by octopus.sh (which sources this after shifting "incident" off "$@").
# The record side of incident response: open, update, close, postmortem, list.

IN_CLI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./incident-lib.sh
source "$IN_CLI_DIR/incident-lib.sh"

IN_USAGE='usage: octopus incident new "<title>" --sev SEV1..4 [--ic <name>] [--comms <name>] [--private]
       octopus incident update "<note>" [--status open|mitigated|monitoring] [--id <id>] [--private]
       octopus incident close ["<note>"] [--id <id>] [--private]
       octopus incident postmortem [--id <id>] [--private]
       octopus incident list [--all] [--private]'

sub="${1:-}"; shift 2>/dev/null || true
IN_ID=""; IN_SEV=""; IN_STATUS=""; IN_TEXT=""; IN_PRIVATE=0; IN_ALL=0; IN_IC=""; IN_COMMS=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --sev)     IN_SEV="${2:-}"; shift 2 ;;
    --id)      IN_ID="${2:-}"; shift 2 ;;
    --status)  IN_STATUS="${2:-}"; shift 2 ;;
    --ic)      IN_IC="${2:-}"; shift 2 ;;
    --comms)   IN_COMMS="${2:-}"; shift 2 ;;
    --private) IN_PRIVATE=1; shift ;;
    --all)     IN_ALL=1; shift ;;
    -h|--help) echo "$IN_USAGE" >&2; exit 0 ;;
    -*) echo "Unknown incident option: $1" >&2; echo "$IN_USAGE" >&2; exit 1 ;;
    *)  IN_TEXT="$1"; shift ;;
  esac
done

case "$sub" in
  new)        in_new "$IN_TEXT" "$IN_SEV" ;;
  update)     in_update "$IN_ID" "$IN_TEXT" "$IN_STATUS" ;;
  close)      in_close "$IN_ID" "$IN_TEXT" ;;
  postmortem) in_postmortem "$IN_ID" ;;
  list)       in_list ;;
  -h|--help|"") echo "$IN_USAGE" >&2; [[ -n "$sub" ]]; exit $? ;;
  *) echo "Unknown incident subcommand: $sub" >&2; echo "$IN_USAGE" >&2; exit 1 ;;
esac
