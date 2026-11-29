#!/usr/bin/env bash
# cli/lib/impact.sh — `octopus impact` subcommand (RM-198).
# Dispatched by octopus.sh (which sources this after shifting "impact" off "$@").
# A grounded impact report — git, PRs and assistant sessions — written to your
# user config, never to a repo.

IM_CLI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./impact-lib.sh
source "$IM_CLI_DIR/impact-lib.sh"

IM_USAGE="usage: octopus impact [--since week|month|quarter|<N>d] [--repo <path>]... [--author <email>] [--project <name>] [--no-sessions] [--out-dir <dir>]"
IM_WINDOW="30d"; IM_REPOS=(); IM_AUTHOR=""; IM_PROJECT=""; IM_OUT_DIR=""; IM_NO_SESSIONS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --since)       IM_WINDOW="${2:-}"; shift 2 ;;
    --repo)        IM_REPOS+=("${2:-}"); shift 2 ;;
    --author)      IM_AUTHOR="${2:-}"; shift 2 ;;
    --project)     IM_PROJECT="${2:-}"; shift 2 ;;
    --out-dir)     IM_OUT_DIR="${2:-}"; shift 2 ;;
    --no-sessions) IM_NO_SESSIONS=1; shift ;;
    -h|--help) echo "$IM_USAGE" >&2; exit 0 ;;
    *) echo "Unknown impact option: $1" >&2; echo "$IM_USAGE" >&2; exit 1 ;;
  esac
done

im_run
