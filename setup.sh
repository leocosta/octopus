#!/usr/bin/env bash
set -euo pipefail

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Unified visual vocabulary (ui_banner, ui_kv, ui_step, ui_done, ui_warn, ui_error, ui_detail, ...)
# OCTOPUS_VERBOSE=1 surfaces per-file detail; default is grouped per-agent output.
# shellcheck source=cli/lib/ui.sh
source "$OCTOPUS_DIR/cli/lib/ui.sh"
# shellcheck source=cli/lib/bundle-aliases.sh
source "$OCTOPUS_DIR/cli/lib/bundle-aliases.sh"
# Setup writes every agent config through python3 — resolve a working one (on
# Windows `python3` is the Store alias) and stop here, loudly, if there is none.
# shellcheck source=cli/lib/python.sh
source "$OCTOPUS_DIR/cli/lib/python.sh"
octopus_require_python || exit 1

if [[ -z "${PROJECT_ROOT:-}" ]]; then
  # Self-setup path: running setup.sh inside the octopus repo itself.
  # Normal invocation goes through 'octopus setup', which exports PROJECT_ROOT
  # to the caller's working directory (cli/lib/setup.sh). Falling back to $PWD
  # here keeps direct `bash setup.sh` invocations sensible for contributors.
  if [[ -f "$OCTOPUS_DIR/.octopus.yml" ]]; then
    PROJECT_ROOT="$OCTOPUS_DIR"
  else
    PROJECT_ROOT="$PWD"
  fi
fi
OCTOPUS_CANONICAL_CLI="${OCTOPUS_CANONICAL_CLI:-octopus}"

# RM-018 — Install scope. "repo" (default) writes everything relative to
# PROJECT_ROOT (the consuming repository). "user" writes relative to $HOME so
# the config merges with every Claude Code / Codex / Gemini session on this
# machine (agents already merge ~/.claude/ with <repo>/.claude/; Octopus
# leverages that layering).
OCTOPUS_SCOPE="${OCTOPUS_SCOPE:-repo}"
case "$OCTOPUS_SCOPE" in
  repo|user) ;;
  *) ui_error "Invalid OCTOPUS_SCOPE '$OCTOPUS_SCOPE' — use 'repo' or 'user'."; exit 1 ;;
esac

# Helper for scope-specific branches in delivery code.
_is_user_scope() { [[ "$OCTOPUS_SCOPE" == "user" ]]; }

# INSTALL_ROOT is resolved *lazily* via this function so tests (and any caller
# that mutates PROJECT_ROOT after sourcing setup.sh) see the current value at
# call time. Every delivery handler references "$(_install_root)" instead of a
# frozen variable.
_install_root() {
  if _is_user_scope; then
    printf '%s' "$HOME"
  else
    printf '%s' "$PROJECT_ROOT"
  fi
}

# XDG-compliant user-scope config directory (manifest + .env live here).
OCTOPUS_USER_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/octopus"

# (Agent output paths are now read from agents/<name>/manifest.yml)

# Parsed config arrays
declare -a OCTOPUS_RULES=()
declare -a OCTOPUS_SKILLS=()
declare -a OCTOPUS_BUNDLES=()
declare -a OCTOPUS_EXCLUDE=()
OCTOPUS_HOOKS="false"
OCTOPUS_DESTRUCTIVE_GUARD="true"   # RM-033: default enabled when hooks are on
declare -a OCTOPUS_DISABLED_HOOKS_CFG=()   # disabledHooks: in .octopus.yml
declare -a OCTOPUS_AGENTS=()
declare -A OCTOPUS_AGENT_OUTPUT=()
declare -a OCTOPUS_MCP=()
declare -a OCTOPUS_CMD_NAMES=()
declare -a OCTOPUS_CMD_DESCS=()
declare -a OCTOPUS_CMD_RUNS=()
OCTOPUS_WORKFLOW=false
OCTOPUS_POST_MERGE_AUDIT_HOOK="true"   # RM-029: default enabled; set false to opt out
declare -a OCTOPUS_ROLES=()
declare -a OCTOPUS_REVIEWERS=()
OCTOPUS_KNOWLEDGE_ENABLED="false"
OCTOPUS_KNOWLEDGE_MODE=""               # "auto" or "explicit"
OCTOPUS_KNOWLEDGE_DIR="knowledge"       # configurable via knowledge_dir: in .octopus.yml
declare -a OCTOPUS_KNOWLEDGE_LIST=()
declare -A OCTOPUS_KNOWLEDGE_ROLES=()   # key=role, value=comma-separated modules
declare -a OCTOPUS_PERMISSIONS_ALLOW=()
declare -a OCTOPUS_PERMISSIONS_DENY=()
OCTOPUS_PERMISSIONS_MODE=""             # "explicit" | "defaults" | ""
OCTOPUS_EFFORT_LEVEL=""                 # "low" | "medium" | "high" | "xhigh" | "max"
OCTOPUS_LANGUAGE_DOCS=""    # language for specs/ADRs/RFCs/README (empty = auto-detect)
OCTOPUS_LANGUAGE_CODE=""    # language for code comments, commit messages, PR descriptions (empty = auto-detect)
OCTOPUS_LANGUAGE_UI=""      # language for UI/user-facing content (empty = auto-detect)

# Boris tips — Claude Code settings.json passthroughs
OCTOPUS_WORKTREE=""            # RM-011: "true" enables worktree isolation for agent runs
OCTOPUS_PERMISSION_MODE=""     # RM-012: "auto" | "plan" | "default" | "acceptEdits" | "bypassPermissions"
OCTOPUS_MEMORY=""              # RM-013: "true" enables auto-memory capture
OCTOPUS_DREAM=""               # RM-013: "true" schedules auto-dream (memory consolidation subagent)
OCTOPUS_SANDBOX=""             # RM-014: "true" enables CC's sandbox on tool calls
OCTOPUS_OUTPUT_STYLE=""        # RM-015: "concise" | "verbose" | "structured" | "explanatory"
OCTOPUS_GITHUB_ACTION=""       # RM-016: "true" scaffolds .github/workflows/claude.yml
OCTOPUS_WORKSPACE_PATH=""      # RM-069: path to shared workspace repo with rules/

# Reads a bundle YAML file and appends its components into the global
# OCTOPUS_* arrays. Does NOT de-duplicate — that is expand_bundles()'s
# responsibility (a bundle is a logical grouping; two bundles can legally
# reference the same skill).
_load_bundle() {
  local name="$1"
  local file="$OCTOPUS_DIR/bundles/${name}.yml"

  if [[ ! -f "$file" ]]; then
    # A stale .octopus.yml must never abort setup. First try the rename alias
    # map; if that resolves to a real bundle, use it and tell the user. Otherwise
    # warn and skip — a removed/renamed/typo'd bundle is non-fatal.
    local aliased; aliased="$(_bundle_alias "$name")"
    if [[ -n "$aliased" && -f "$OCTOPUS_DIR/bundles/${aliased}.yml" ]]; then
      echo "Note: bundle '$name' was renamed to '$aliased' — using '$aliased'. Update .octopus.yml to silence this." >&2
      name="$aliased"
      file="$OCTOPUS_DIR/bundles/${name}.yml"
    else
      echo "Warning: skipping unknown bundle '$name' (no bundles/${name}.yml) — update .octopus.yml." >&2
      return 0
    fi
  fi

  local parsed
  parsed=$(python3 - "$file" <<'PYEOF'
import sys, re

path = sys.argv[1]
with open(path) as f:
    lines = f.readlines()

section = None
out = {"skills": [], "roles": [], "rules": [], "mcp": []}

def clean(value):
    # Strip a trailing inline YAML comment (whitespace + '#' ... end of line),
    # then surrounding quotes/whitespace. Member names never contain '#'.
    value = re.sub(r"\s+#.*$", "", value)
    return value.strip().strip('"').strip("'")

for raw in lines:
    line = raw.rstrip()
    if not line or line.lstrip().startswith("#"):
        continue
    m = re.match(r"^([a-z_]+):\s*(.*)$", line)
    if m:
        key, val = m.group(1), m.group(2)
        if key in out:
            section = key
            cleaned = clean(val)
            if cleaned and cleaned != "[]":
                out[key].append(cleaned)
        else:
            section = None
        continue
    m = re.match(r"^\s+-\s+(.+)$", line)
    if m and section:
        out[section].append(clean(m.group(1)))

for key in ("skills", "roles", "rules", "mcp"):
    for item in out[key]:
        if item and item != "[]":
            print(f"{key}\t{item}")
PYEOF
  )

  while IFS=$'\t' read -r key value; do
    [[ -z "$key" ]] && continue
    case "$key" in
      skills) OCTOPUS_SKILLS+=("$value") ;;
      roles)  OCTOPUS_ROLES+=("$value") ;;
      rules)  OCTOPUS_RULES+=("$value") ;;
      mcp)    OCTOPUS_MCP+=("$value") ;;
    esac
  done <<< "$parsed"
}

# Expands OCTOPUS_BUNDLES into the component arrays. Must be called after
# parse_octopus_yml (which populates OCTOPUS_BUNDLES plus any user-explicit
# skills/roles/rules/mcp). Bundle components are appended to whatever the
# user already declared explicitly; duplicates across bundles or between
# bundles and explicit entries are removed.
expand_bundles() {
  if [[ ${#OCTOPUS_BUNDLES[@]} -eq 0 ]]; then return 0; fi

  local name
  for name in "${OCTOPUS_BUNDLES[@]}"; do
    _load_bundle "$name"
  done

  _dedupe_array OCTOPUS_SKILLS
  _dedupe_array OCTOPUS_ROLES
  _dedupe_array OCTOPUS_RULES
  _dedupe_array OCTOPUS_MCP

  # Resolve skill-level depends_on after bundle union so composer
  # skills pull their dependencies regardless of whether the bundle
  # or the user's explicit list introduced them.
  _resolve_skill_dependencies
}

# Reads the 'depends_on:' block from a skill's SKILL.md frontmatter
# and echoes each declared dependency name, one per line. Returns
# empty if the field is absent or malformed (by design — an edge
# case should not take the whole setup down).
_read_skill_depends_on() {
  local skill_name="$1"
  local skill_file="$OCTOPUS_DIR/skills/${skill_name}/SKILL.md"
  [[ -f "$skill_file" ]] || return 0

  python3 - "$skill_file" <<'PYEOF'
import re, sys

with open(sys.argv[1]) as f:
    lines = f.readlines()

in_fm = False
fm_lines = []
for line in lines:
    stripped = line.strip()
    if stripped == "---":
        if not in_fm:
            in_fm = True
            continue
        break
    if in_fm:
        fm_lines.append(line.rstrip())

in_deps = False
for line in fm_lines:
    if re.match(r"^depends_on:\s*$", line):
        in_deps = True
        continue
    if in_deps:
        m = re.match(r"^\s+-\s+([a-z0-9][a-z0-9_-]*)\s*$", line)
        if m:
            print(m.group(1))
        elif re.match(r"^[a-z_]+:", line):
            break
PYEOF
}

# Walk OCTOPUS_SKILLS, pulling in any dependency declared via
# 'depends_on:' on each skill's SKILL.md frontmatter. Loops until
# the set stabilizes. Warns on a missing dep, aborts on a cycle or
# excessive depth.
_resolve_skill_dependencies() {
  local max_passes=5
  local pass=0
  local changed="true"

  while [[ "$changed" == "true" ]]; do
    changed="false"
    pass=$((pass + 1))
    if [[ "$pass" -gt "$max_passes" ]]; then
      echo "Error: skill dependency resolution exceeded $max_passes passes — possible cycle." >&2
      return 1
    fi

    local -a visiting=("${OCTOPUS_SKILLS[@]}")
    local skill dep
    for skill in "${visiting[@]}"; do
      while IFS= read -r dep; do
        [[ -z "$dep" ]] && continue

        if [[ "$dep" == "$skill" ]]; then
          echo "Error: skill dependency cycle detected: $skill → $dep" >&2
          return 1
        fi

        local already="false"
        local s
        for s in "${OCTOPUS_SKILLS[@]}"; do
          if [[ "$s" == "$dep" ]]; then already="true"; break; fi
        done
        if [[ "$already" == "true" ]]; then continue; fi

        if [[ ! -f "$OCTOPUS_DIR/skills/${dep}/SKILL.md" ]]; then
          echo "Warning: skill '$skill' depends_on '$dep', but $OCTOPUS_DIR/skills/${dep}/SKILL.md was not found — skipping." >&2
          continue
        fi

        OCTOPUS_SKILLS+=("$dep")
        changed="true"

        local back
        while IFS= read -r back; do
          if [[ "$back" == "$skill" ]]; then
            echo "Error: skill dependency cycle detected: $skill → $dep → $skill" >&2
            return 1
          fi
        done < <(_read_skill_depends_on "$dep")
      done < <(_read_skill_depends_on "$skill")
    done
  done

  _dedupe_array OCTOPUS_SKILLS
  return 0
}

# _dedupe_array <name-of-array>
# Rewrites the named array with duplicates removed, preserving first-seen order.
_dedupe_array() {
  local arr_name="$1"
  local -a seen=()
  local -a result=()
  local item s dup
  eval "local -a src=(\"\${${arr_name}[@]}\")"
  for item in "${src[@]}"; do
    dup="false"
    for s in "${seen[@]}"; do
      if [[ "$s" == "$item" ]]; then dup="true"; break; fi
    done
    if [[ "$dup" == "false" ]]; then
      seen+=("$item")
      result+=("$item")
    fi
  done
  eval "${arr_name}=(\"\${result[@]}\")"
}

# RM-144 — drop members listed under `exclude:` in .octopus.yml from the
# resolved skills/roles/rules, after bundle/profile expansion. Lets a repo
# subtract a single member a bundle/profile pulled (e.g. exclude: [dba-mongodb])
# without abandoning the bundle. Same eval idiom as _dedupe_array (bash 3.2).
_apply_excludes() {
  [[ ${#OCTOPUS_EXCLUDE[@]} -eq 0 ]] && return 0
  local arr_name item ex keep
  for arr_name in OCTOPUS_SKILLS OCTOPUS_ROLES OCTOPUS_RULES; do
    eval "local -a src=(\"\${${arr_name}[@]}\")"
    local -a result=()
    for item in "${src[@]}"; do
      keep="true"
      for ex in "${OCTOPUS_EXCLUDE[@]}"; do
        [[ "$item" == "$ex" ]] && { keep="false"; break; }
      done
      [[ "$keep" == "true" ]] && result+=("$item")
    done
    eval "${arr_name}=(\"\${result[@]}\")"
  done
}

# disabledHooks: from .octopus.yml joins OCTOPUS_DISABLED_HOOKS (which an env
# override can still extend), so deliver_hooks filters them on EVERY run — the
# env var alone lasted one setup and the hooks came back on `octopus update`.
_merge_disabled_hooks_cfg() {
  local _id _known
  [[ ${#OCTOPUS_DISABLED_HOOKS_CFG[@]} -gt 0 ]] || return 0
  # shellcheck source=cli/lib/hook-catalog.sh
  source "$OCTOPUS_DIR/cli/lib/hook-catalog.sh" 2>/dev/null || true
  for _id in "${OCTOPUS_DISABLED_HOOKS_CFG[@]}"; do
    if declare -F hook_catalog_known >/dev/null && ! hook_catalog_known "$_id"; then
      ui_warn "disabledHooks: unknown hook '$_id' (see 'octopus hooks list')"
      continue
    fi
    OCTOPUS_DISABLED_HOOKS="${OCTOPUS_DISABLED_HOOKS:+$OCTOPUS_DISABLED_HOOKS,}$_id"
  done
  export OCTOPUS_DISABLED_HOOKS
}
parse_octopus_yml() {
  local file="$1"
  local current_section=""
  local pending_agent_name=""
  local pending_cmd_name=""
  local pending_cmd_desc=""
  local pending_cmd_run=""
  local current_knowledge_subsection=""
  local current_knowledge_role=""
  local current_permissions_subsection=""

  _flush_pending_cmd() {
    if [[ -n "$pending_cmd_name" ]]; then
      OCTOPUS_CMD_NAMES+=("$pending_cmd_name")
      OCTOPUS_CMD_DESCS+=("$pending_cmd_desc")
      OCTOPUS_CMD_RUNS+=("$pending_cmd_run")
      pending_cmd_name=""
      pending_cmd_desc=""
      pending_cmd_run=""
    fi
  }

  while IFS= read -r line || [[ -n "$line" ]]; do
    # A manifest saved on Windows (Notepad, or Python's text mode) has CRLF:
    # every value would end in \r ("typecheck\r" is not a hook id).
    line="${line%$'\r'}"
    # Skip empty lines and comments
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue

    # disabledHooks: — the agent hooks this repo turns off, persisted so every
    # setup run (including the one `octopus update` triggers) honours it.
    # Inline `disabledHooks: [a, b]` or a block list below the key.
    if [[ "$line" =~ ^disabledHooks:[[:space:]]*\[(.*)\][[:space:]]*(#.*)?$ ]]; then
      local _dh _dhs="${BASH_REMATCH[1]}"
      while [[ -n "$_dhs" ]]; do
        _dh="${_dhs%%,*}"
        [[ "$_dhs" == *,* ]] && _dhs="${_dhs#*,}" || _dhs=""
        _dh="${_dh//[[:space:]\"\']/}"
        [[ -n "$_dh" ]] && OCTOPUS_DISABLED_HOOKS_CFG+=("$_dh")
      done
      current_section=""
      continue
    fi
    if [[ "$line" =~ ^disabledHooks:[[:space:]]*(#.*)?$ ]]; then
      _flush_pending_cmd
      current_section="disabledHooks"
      continue
    fi

    # Handle inline boolean: workflow: true/false
    if [[ "$line" =~ ^([a-zA-Z]+):[[:space:]]+(true|false)[[:space:]]*$ ]]; then
      local key="${BASH_REMATCH[1]}"
      local val="${BASH_REMATCH[2]}"
      case "$key" in
        workflow)     OCTOPUS_WORKFLOW="$val" ;;
        hooks)        OCTOPUS_HOOKS="$val" ;;
        knowledge)    OCTOPUS_KNOWLEDGE_ENABLED="true"; OCTOPUS_KNOWLEDGE_MODE="auto" ;;
        worktree)     OCTOPUS_WORKTREE="$val" ;;
        memory)       OCTOPUS_MEMORY="$val" ;;
        dream)        OCTOPUS_DREAM="$val" ;;
        sandbox)      OCTOPUS_SANDBOX="$val" ;;
        githubAction) OCTOPUS_GITHUB_ACTION="$val" ;;
        destructiveGuard) OCTOPUS_DESTRUCTIVE_GUARD="$val" ;;
        postMergeAuditHook) OCTOPUS_POST_MERGE_AUDIT_HOOK="$val" ;;
      esac
      current_section=""
      continue
    fi

    # Handle inline string value: context: path/to/file, knowledge_dir: docs/ai, effortLevel: high
    if [[ "$line" =~ ^([a-zA-Z][a-zA-Z_]*):[[:space:]]+([^#\[]+)[[:space:]]*$ ]]; then
      local key="${BASH_REMATCH[1]}"
      local val="${BASH_REMATCH[2]}"
      # Trim trailing whitespace
      val="${val%"${val##*[![:space:]]}"}"
      case "$key" in
        hooks)          OCTOPUS_HOOKS="$val" ;;
        knowledge_dir)  OCTOPUS_KNOWLEDGE_DIR="$val" ;;
        effortLevel)    OCTOPUS_EFFORT_LEVEL="$val" ;;
        permissionMode) OCTOPUS_PERMISSION_MODE="$val" ;;
        workspace)      OCTOPUS_WORKSPACE_PATH="${val/#\~/$HOME}" ;;
        outputStyle)    OCTOPUS_OUTPUT_STYLE="$val" ;;
        scope)
          # Warn when the manifest declares a scope different from the one
          # actually in effect (CLI flag or env var took precedence).
          if [[ "$val" != "$OCTOPUS_SCOPE" ]]; then
            ui_warn "Manifest declares 'scope: $val' but active scope is '$OCTOPUS_SCOPE' (flag/env override). Continuing with '$OCTOPUS_SCOPE'."
          fi
          ;;
        language)
          OCTOPUS_LANGUAGE_DOCS="$val"
          OCTOPUS_LANGUAGE_CODE="$val"
          OCTOPUS_LANGUAGE_UI="$val"
          ;;
      esac
      # Don't set current_section — this is an inline value, not a section
      continue
    fi

    # Detect section headers (top-level keys ending with :)
    # Handle inline empty arrays like "mcp: []"
    if [[ "$line" =~ ^([a-z]+):[[:space:]]*\[\][[:space:]]*$ ]]; then
      _flush_pending_cmd
      current_section="${BASH_REMATCH[1]}"
      continue
    fi
    if [[ "$line" =~ ^([a-z]+):$ ]]; then
      _flush_pending_cmd
      current_section="${BASH_REMATCH[1]}"
      current_knowledge_subsection=""
      current_knowledge_role=""
      current_permissions_subsection=""
      [[ "$current_section" == "permissions" ]] && OCTOPUS_PERMISSIONS_MODE="explicit"
      continue
    fi

    # Handle permissions: sub-sections (allow:/deny:)
    if [[ "$current_section" == "permissions" ]]; then
      if [[ "$line" =~ ^[[:space:]]+(allow|deny):[[:space:]]*$ ]]; then
        current_permissions_subsection="${BASH_REMATCH[1]}"
        continue
      fi
    fi

    # Handle knowledge: sub-sections (modules:/roles:) and role name entries
    if [[ "$current_section" == "knowledge" ]]; then
      if [[ "$line" =~ ^[[:space:]]+(modules|roles):[[:space:]]*$ ]]; then
        current_knowledge_subsection="${BASH_REMATCH[1]}"
        OCTOPUS_KNOWLEDGE_ENABLED="true"
        [[ "$current_knowledge_subsection" == "modules" ]] && OCTOPUS_KNOWLEDGE_MODE="explicit"
        current_knowledge_role=""
        continue
      fi
      if [[ "$current_knowledge_subsection" == "roles" && "$line" =~ ^[[:space:]]+([a-zA-Z][a-zA-Z0-9_-]*):[[:space:]]*$ ]]; then
        current_knowledge_role="${BASH_REMATCH[1]}"
        continue
      fi
    fi

    # Handle language: sub-keys (docs:, code:, ui:)
    if [[ "$current_section" == "language" ]]; then
      if [[ "$line" =~ ^[[:space:]]+(docs|code|ui):[[:space:]]+(.+)$ ]]; then
        local lang_key="${BASH_REMATCH[1]}"
        local lang_val="${BASH_REMATCH[2]}"
        lang_val="${lang_val%"${lang_val##*[![:space:]]}"}"
        case "$lang_key" in
          docs) OCTOPUS_LANGUAGE_DOCS="$lang_val" ;;
          code) OCTOPUS_LANGUAGE_CODE="$lang_val" ;;
          ui)   OCTOPUS_LANGUAGE_UI="$lang_val" ;;
        esac
        continue
      fi
    fi

    # Handle list items (  - value)
    if [[ "$line" =~ ^[[:space:]]+-[[:space:]]+(.+)$ ]]; then
      local value="${BASH_REMATCH[1]}"
      # Strip a trailing inline YAML comment (whitespace + '#' ... to end of line)
      if [[ "$value" =~ ^(.*[^[:space:]])[[:space:]]+#.*$ ]]; then
        value="${BASH_REMATCH[1]}"
      fi

      # Check if it's a "name: value" entry
      if [[ "$value" =~ ^name:[[:space:]]+(.+)$ ]]; then
        if [[ "$current_section" == "commands" ]]; then
          _flush_pending_cmd
          pending_cmd_name="${BASH_REMATCH[1]}"
        else
          pending_agent_name="${BASH_REMATCH[1]}"
        fi
        continue
      fi

      case "$current_section" in
        bundles)   OCTOPUS_BUNDLES+=("$value") ;;
        exclude)   OCTOPUS_EXCLUDE+=("$value") ;;
        rules)     OCTOPUS_RULES+=("$value") ;;
        skills)    OCTOPUS_SKILLS+=("$value") ;;
        agents)    OCTOPUS_AGENTS+=("$value") ;;
        mcp)       OCTOPUS_MCP+=("$value") ;;
        roles)     OCTOPUS_ROLES+=("$value") ;;
        reviewers) OCTOPUS_REVIEWERS+=("$value") ;;
        disabledHooks) OCTOPUS_DISABLED_HOOKS_CFG+=("${value//[\"\']/}") ;;
        knowledge)
          if [[ "$current_knowledge_subsection" == "roles" && -n "$current_knowledge_role" ]]; then
            if [[ -n "${OCTOPUS_KNOWLEDGE_ROLES[$current_knowledge_role]:-}" ]]; then
              OCTOPUS_KNOWLEDGE_ROLES["$current_knowledge_role"]+=",$value"
            else
              OCTOPUS_KNOWLEDGE_ROLES["$current_knowledge_role"]="$value"
            fi
          else
            # Format B (simple list) or Format C modules sub-section
            OCTOPUS_KNOWLEDGE_LIST+=("$value")
            OCTOPUS_KNOWLEDGE_ENABLED="true"
            OCTOPUS_KNOWLEDGE_MODE="explicit"
          fi
          ;;
      esac
      continue
    fi

    # Handle indented key: value (for agent output override)
    if [[ "$line" =~ ^[[:space:]]+output:[[:space:]]+(.+)$ && -n "$pending_agent_name" ]]; then
      OCTOPUS_AGENTS+=("$pending_agent_name")
      OCTOPUS_AGENT_OUTPUT["$pending_agent_name"]="${BASH_REMATCH[1]}"
      pending_agent_name=""
      continue
    fi

    # Handle indented key: value (for command fields)
    if [[ "$current_section" == "commands" && -n "$pending_cmd_name" ]]; then
      if [[ "$line" =~ ^[[:space:]]+description:[[:space:]]+(.+)$ ]]; then
        pending_cmd_desc="${BASH_REMATCH[1]}"
        continue
      fi
      if [[ "$line" =~ ^[[:space:]]+run:[[:space:]]+(.+)$ ]]; then
        pending_cmd_run="${BASH_REMATCH[1]}"
        continue
      fi
    fi
  done < "$file"

  # Flush any pending entries
  if [[ -n "$pending_agent_name" ]]; then
    OCTOPUS_AGENTS+=("$pending_agent_name")
    pending_agent_name=""
  fi
  _flush_pending_cmd
}

# Manifest variables (populated by load_manifest)
MANIFEST_OUTPUT=""
MANIFEST_CONTENT_MODE=""
MANIFEST_CAP_RULES="false"
MANIFEST_CAP_SKILLS="false"
MANIFEST_CAP_HOOKS="false"
MANIFEST_CAP_COMMANDS="false"
MANIFEST_CAP_PROMPT_FILES="false"
MANIFEST_CAP_CLI_AGENTS="false"
MANIFEST_CAP_AGENTS="false"
MANIFEST_CAP_MCP="false"
MANIFEST_CAP_HOOKS_VIA_SHELL="false"
MANIFEST_DELIVERY_RULES_METHOD=""
MANIFEST_DELIVERY_RULES_TARGET=""
MANIFEST_DELIVERY_RULES_INSTRUCTIONS_EXT="false"
MANIFEST_DELIVERY_SKILLS_METHOD=""
MANIFEST_DELIVERY_SKILLS_TARGET=""
MANIFEST_DELIVERY_CORE_METHOD=""
MANIFEST_DELIVERY_CORE_TARGET=""
MANIFEST_DELIVERY_HOOKS_METHOD=""
MANIFEST_DELIVERY_HOOKS_TARGET=""
MANIFEST_DELIVERY_COMMANDS_METHOD=""
MANIFEST_DELIVERY_COMMANDS_TARGET=""
MANIFEST_DELIVERY_COMMANDS_PREFIX=""
MANIFEST_DELIVERY_CLI_AGENTS_TARGET=""
MANIFEST_DELIVERY_CLI_AGENTS_SELECT=""
MANIFEST_DELIVERY_AGENTS_METHOD=""
MANIFEST_DELIVERY_AGENTS_TARGET=""
MANIFEST_DELIVERY_MCP_METHOD=""
MANIFEST_DELIVERY_MCP_TARGET=""
MANIFEST_DELIVERY_MCP_COMMAND=""
declare -a MANIFEST_MCP_EXTRA_METHODS=()
declare -a MANIFEST_MCP_EXTRA_TARGETS=()
declare -a MANIFEST_GITIGNORE_EXTRA=()

load_manifest() {
  local agent="$1"
  local manifest="$OCTOPUS_DIR/agents/$agent/manifest.yml"

  if [[ ! -f "$manifest" ]]; then
    echo "ERROR: No manifest found for agent '$agent'. Create agents/$agent/manifest.yml."
    exit 1
  fi

  # Reset manifest variables
  MANIFEST_OUTPUT=""
  MANIFEST_CONTENT_MODE=""
  MANIFEST_CAP_RULES="false"
  MANIFEST_CAP_SKILLS="false"
  MANIFEST_CAP_HOOKS="false"
  MANIFEST_CAP_COMMANDS="false"
  MANIFEST_CAP_PROMPT_FILES="false"
  MANIFEST_CAP_CLI_AGENTS="false"
  MANIFEST_CAP_AGENTS="false"
  MANIFEST_CAP_MCP="false"
  MANIFEST_CAP_HOOKS_VIA_SHELL="false"
  MANIFEST_DELIVERY_RULES_METHOD=""
  MANIFEST_DELIVERY_RULES_TARGET=""
  MANIFEST_DELIVERY_RULES_INSTRUCTIONS_EXT="false"
  MANIFEST_DELIVERY_SKILLS_METHOD=""
  MANIFEST_DELIVERY_SKILLS_TARGET=""
  MANIFEST_DELIVERY_CORE_METHOD=""
  MANIFEST_DELIVERY_CORE_TARGET=""
  MANIFEST_DELIVERY_HOOKS_METHOD=""
  MANIFEST_DELIVERY_HOOKS_TARGET=""
  MANIFEST_DELIVERY_COMMANDS_METHOD=""
  MANIFEST_DELIVERY_COMMANDS_TARGET=""
  MANIFEST_DELIVERY_COMMANDS_PREFIX=""
  MANIFEST_DELIVERY_CLI_AGENTS_TARGET=""
  MANIFEST_DELIVERY_CLI_AGENTS_SELECT=""
  MANIFEST_DELIVERY_AGENTS_METHOD=""
  MANIFEST_DELIVERY_AGENTS_TARGET=""
  MANIFEST_DELIVERY_MCP_METHOD=""
  MANIFEST_DELIVERY_MCP_TARGET=""
  MANIFEST_DELIVERY_MCP_COMMAND=""
  MANIFEST_MCP_EXTRA_METHODS=()
  MANIFEST_MCP_EXTRA_TARGETS=()
  MANIFEST_GITIGNORE_EXTRA=()
  MANIFEST_CAP_KNOWLEDGE="false"
  MANIFEST_DELIVERY_KNOWLEDGE_METHOD=""
  MANIFEST_DELIVERY_KNOWLEDGE_TARGET=""

  local current_section=""
  local current_delivery=""
  local in_mcp_extra=false
  local in_gitignore_extra=false

  while IFS= read -r line || [[ -n "$line" ]]; do
    # Skip empty lines and comments
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue

    # Top-level key: value (or inline empty array like "gitignore_extra: []")
    if [[ "$line" =~ ^([a-z_]+):[[:space:]]+(.+)$ ]]; then
      local key="${BASH_REMATCH[1]}"
      local val="${BASH_REMATCH[2]}"
      in_mcp_extra=false
      in_gitignore_extra=false
      case "$key" in
        output) MANIFEST_OUTPUT="$val" ;;
        content_mode) MANIFEST_CONTENT_MODE="$val" ;;
        name) ;; # informational only
        gitignore_extra) ;; # inline empty array, nothing to do
        mcp_extra) ;; # inline empty array, nothing to do
      esac
      continue
    fi

    # Section headers
    if [[ "$line" =~ ^([a-z_]+):$ ]]; then
      current_section="${BASH_REMATCH[1]}"
      current_delivery=""
      in_mcp_extra=false
      in_gitignore_extra=false
      if [[ "$current_section" == "mcp_extra" ]]; then
        in_mcp_extra=true
      elif [[ "$current_section" == "gitignore_extra" ]]; then
        in_gitignore_extra=true
      fi
      continue
    fi

    # Delivery sub-section (e.g., "  rules:")
    if [[ "$line" =~ ^[[:space:]]{2}([a-z_]+):$ && "$current_section" == "delivery" ]]; then
      current_delivery="${BASH_REMATCH[1]}"
      continue
    fi

    # Capability values (e.g., "  native_rules: true")
    if [[ "$line" =~ ^[[:space:]]+([a-z_]+):[[:space:]]+(true|false)$ && "$current_section" == "capabilities" ]]; then
      local cap_key="${BASH_REMATCH[1]}"
      local cap_val="${BASH_REMATCH[2]}"
      case "$cap_key" in
        native_rules)      MANIFEST_CAP_RULES="$cap_val" ;;
        native_skills)     MANIFEST_CAP_SKILLS="$cap_val" ;;
        native_hooks)      MANIFEST_CAP_HOOKS="$cap_val" ;;
        native_commands)   MANIFEST_CAP_COMMANDS="$cap_val" ;;
        native_prompt_files) MANIFEST_CAP_PROMPT_FILES="$cap_val" ;;
        native_cli_agents) MANIFEST_CAP_CLI_AGENTS="$cap_val" ;;
        native_agents)     MANIFEST_CAP_AGENTS="$cap_val" ;;
        native_mcp)        MANIFEST_CAP_MCP="$cap_val" ;;
        hooks_via_shell)   MANIFEST_CAP_HOOKS_VIA_SHELL="$cap_val" ;;
        native_knowledge)  MANIFEST_CAP_KNOWLEDGE="$cap_val" ;;
      esac
      continue
    fi

    # Delivery key: value (e.g., "    method: symlink")
    if [[ "$line" =~ ^[[:space:]]+([a-z_]+):[[:space:]]+(.+)$ && "$current_section" == "delivery" && -n "$current_delivery" ]]; then
      local dkey="${BASH_REMATCH[1]}"
      local dval="${BASH_REMATCH[2]}"
      # Remove surrounding quotes
      dval="${dval%\"}"
      dval="${dval#\"}"
      case "${current_delivery}_${dkey}" in
        rules_method)            MANIFEST_DELIVERY_RULES_METHOD="$dval" ;;
        rules_target)            MANIFEST_DELIVERY_RULES_TARGET="$dval" ;;
        rules_instructions_ext)  MANIFEST_DELIVERY_RULES_INSTRUCTIONS_EXT="$dval" ;;
        skills_method)   MANIFEST_DELIVERY_SKILLS_METHOD="$dval" ;;
        skills_target)   MANIFEST_DELIVERY_SKILLS_TARGET="$dval" ;;
        core_method)     MANIFEST_DELIVERY_CORE_METHOD="$dval" ;;
        core_target)     MANIFEST_DELIVERY_CORE_TARGET="$dval" ;;
        hooks_method)    MANIFEST_DELIVERY_HOOKS_METHOD="$dval" ;;
        hooks_target)    MANIFEST_DELIVERY_HOOKS_TARGET="$dval" ;;
        commands_method) MANIFEST_DELIVERY_COMMANDS_METHOD="$dval" ;;
        commands_target) MANIFEST_DELIVERY_COMMANDS_TARGET="$dval" ;;
        commands_prefix) MANIFEST_DELIVERY_COMMANDS_PREFIX="$dval" ;;
        commands_cli_agents_target) MANIFEST_DELIVERY_CLI_AGENTS_TARGET="$dval" ;;
        commands_cli_agents_select) MANIFEST_DELIVERY_CLI_AGENTS_SELECT="$dval" ;;
        agents_method)   MANIFEST_DELIVERY_AGENTS_METHOD="$dval" ;;
        agents_target)   MANIFEST_DELIVERY_AGENTS_TARGET="$dval" ;;
        mcp_method)        MANIFEST_DELIVERY_MCP_METHOD="$dval" ;;
        mcp_target)        MANIFEST_DELIVERY_MCP_TARGET="$dval" ;;
        mcp_command)       MANIFEST_DELIVERY_MCP_COMMAND="$dval" ;;
        knowledge_method)  MANIFEST_DELIVERY_KNOWLEDGE_METHOD="$dval" ;;
        knowledge_target)  MANIFEST_DELIVERY_KNOWLEDGE_TARGET="$dval" ;;
      esac
      continue
    fi

    # mcp_extra section
    if [[ "$line" =~ ^mcp_extra:$ ]]; then
      in_mcp_extra=true
      in_gitignore_extra=false
      current_section="mcp_extra"
      continue
    fi

    # mcp_extra list items (method/target)
    if [[ "$in_mcp_extra" == true ]]; then
      if [[ "$line" =~ ^[[:space:]]+-[[:space:]]+method:[[:space:]]+(.+)$ ]]; then
        MANIFEST_MCP_EXTRA_METHODS+=("${BASH_REMATCH[1]}")
        continue
      fi
      if [[ "$line" =~ ^[[:space:]]+method:[[:space:]]+(.+)$ ]]; then
        MANIFEST_MCP_EXTRA_METHODS+=("${BASH_REMATCH[1]}")
        continue
      fi
      if [[ "$line" =~ ^[[:space:]]+target:[[:space:]]+(.+)$ ]]; then
        MANIFEST_MCP_EXTRA_TARGETS+=("${BASH_REMATCH[1]}")
        continue
      fi
    fi

    # gitignore_extra section
    if [[ "$line" =~ ^gitignore_extra:(.*)$ ]]; then
      local rest="${BASH_REMATCH[1]}"
      in_gitignore_extra=true
      in_mcp_extra=false
      current_section="gitignore_extra"
      # Handle inline empty array: "gitignore_extra: []"
      if [[ "$rest" =~ \[\] ]]; then
        in_gitignore_extra=false
      fi
      continue
    fi

    # gitignore_extra list items
    if [[ "$in_gitignore_extra" == true && "$line" =~ ^[[:space:]]+-[[:space:]]+(.+)$ ]]; then
      MANIFEST_GITIGNORE_EXTRA+=("${BASH_REMATCH[1]}")
      continue
    fi
  done < "$manifest"
}

ensure_common_rule() {
  local has_common=false
  for r in "${OCTOPUS_RULES[@]}"; do
    [[ "$r" == "common" ]] && has_common=true
  done
  if ! $has_common; then
    OCTOPUS_RULES=("common" "${OCTOPUS_RULES[@]}")
  fi
}

# --- Dry-run support ---

_dry_run_log() {
  printf "  \033[2m[dry-run]\033[0m %s\n" "$*"
}

# --- Manifest-driven generation functions ---

generate_from_template() {
  local agent="$1"
  local output_path="$2"
  local full_output="$(_install_root)/$output_path"

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would write: $output_path"
    return 0
  fi

  echo "Generating $agent config (template) → $output_path"
  mkdir -p "$(dirname "$full_output")"

  # Build placeholder values
  local rules_lines=""
  local delivery_target="${MANIFEST_DELIVERY_RULES_TARGET:-.claude/rules}"
  for rule in "${OCTOPUS_RULES[@]}"; do
    rules_lines+="- See ${delivery_target}${rule}/ for ${rule} coding rules"$'\n'
  done
  rules_lines="${rules_lines%$'\n'}"

  local skills_lines=""
  local skills_target="${MANIFEST_DELIVERY_SKILLS_TARGET:-.claude/skills}"
  for skill in "${OCTOPUS_SKILLS[@]}"; do
    skills_lines+="- See ${skills_target}${skill}/ for ${skill} skill"$'\n'
  done
  skills_lines="${skills_lines%$'\n'}"

  # Build core content from CORE_FILES. When core is delivered on demand
  # (RM-119), inline only the lightweight pointer (guidelines.md); the heavy
  # reference files load from the delivery target instead of every session.
  local core_content=""
  for core_file in "${CORE_FILES[@]}"; do
    if [[ -n "$MANIFEST_DELIVERY_CORE_METHOD" && "$core_file" != "core/guidelines.md" ]]; then
      continue
    fi
    if [[ -f "$OCTOPUS_DIR/$core_file" ]]; then
      core_content+="$(cat "$OCTOPUS_DIR/$core_file")"
      core_content+=$'\n\n'
    fi
  done

  local template="$OCTOPUS_DIR/agents/$agent/CLAUDE.md"
  awk -v rules="$rules_lines" -v skills="$skills_lines" -v core="$core_content" '{
    if ($0 == "{{RULES}}") {
      print rules
    } else if ($0 == "{{SKILLS}}") {
      if (skills != "") print skills
    } else if ($0 == "{{CORE}}") {
      if (core != "") print core
    } else {
      print
    }
  }' "$template" > "$full_output"

  # Copy settings.json if it exists
  if [[ -f "$OCTOPUS_DIR/agents/$agent/settings.json" ]]; then
    cp "$OCTOPUS_DIR/agents/$agent/settings.json" "$(_install_root)/$(dirname "$output_path")/settings.json"
  fi
}

# Cache git-tracked files once (used by _skill_triggers_match)
_OCTOPUS_GIT_FILES=""
if git rev-parse --is-inside-work-tree &>/dev/null 2>&1; then
  _OCTOPUS_GIT_FILES=$(git ls-files)
fi

_skill_has_triggers() {
  local skill_file="$OCTOPUS_DIR/skills/${1}/SKILL.md"
  grep -q "^triggers:" "$skill_file" 2>/dev/null
}

_skill_triggers_match() {
  local skill_name="$1"
  local skill_file="$OCTOPUS_DIR/skills/${skill_name}/SKILL.md"

  local paths_raw keywords_raw tools_raw
  paths_raw=$(python3 - "$skill_file" <<'PYEOF'
import sys, re
content = open(sys.argv[1]).read()
m = re.search(r'^---\n(.*?)\n---', content, re.DOTALL)
if not m: sys.exit(0)
fm = m.group(1)
tm = re.search(r'triggers:\s*\n((?:\s+\S.*\n)*)', fm)
if not tm: sys.exit(0)
pm = re.search(r'paths:\s*\[([^\]]*)\]', tm.group(0))
if pm:
    items = [x.strip().strip('"\'') for x in pm.group(1).split(',') if x.strip()]
    print('\n'.join(items))
PYEOF
)
  keywords_raw=$(python3 - "$skill_file" <<'PYEOF'
import sys, re
content = open(sys.argv[1]).read()
m = re.search(r'^---\n(.*?)\n---', content, re.DOTALL)
if not m: sys.exit(0)
fm = m.group(1)
tm = re.search(r'triggers:\s*\n((?:\s+\S.*\n)*)', fm)
if not tm: sys.exit(0)
km = re.search(r'keywords:\s*\[([^\]]*)\]', tm.group(0))
if km:
    items = [x.strip().strip('"\'') for x in km.group(1).split(',') if x.strip()]
    print('\n'.join(items))
PYEOF
)
  tools_raw=$(python3 - "$skill_file" <<'PYEOF'
import sys, re
content = open(sys.argv[1]).read()
m = re.search(r'^---\n(.*?)\n---', content, re.DOTALL)
if not m: sys.exit(0)
fm = m.group(1)
tm = re.search(r'triggers:\s*\n((?:\s+\S.*\n)*)', fm)
if not tm: sys.exit(0)
tl = re.search(r'tools:\s*\[([^\]]*)\]', tm.group(0))
if tl:
    items = [x.strip().strip('"\'') for x in tl.group(1).split(',') if x.strip()]
    print('\n'.join(items))
PYEOF
)

  # paths: glob → ERE, match against cached git ls-files
  while IFS= read -r pat; do
    [[ -z "$pat" ]] && continue
    local regex
    regex=$(echo "$pat" | sed \
      's/\./\\./g;
       s/\*\*/DSTAR/g;
       s/\*/[^\/]*/g;
       s/DSTAR/.*/g')
    echo "$_OCTOPUS_GIT_FILES" | grep -qE "$regex" && return 0
  done <<< "$paths_raw"

  # keywords: grep in project root files and docs/
  while IFS= read -r kw; do
    [[ -z "$kw" ]] && continue
    grep -rqiE "$kw" README* package.json pyproject.toml docs/ 2>/dev/null && return 0
  done <<< "$keywords_raw"

  # tools: match against OCTOPUS_MANIFEST_TOOLS array
  while IFS= read -r tool; do
    [[ -z "$tool" ]] && continue
    [[ " ${OCTOPUS_MANIFEST_TOOLS[*]:-} " == *" $tool "* ]] && return 0
  done <<< "$tools_raw"

  return 1
}

_skill_triggers_summary() {
  local skill_file="$OCTOPUS_DIR/skills/${1}/SKILL.md"
  python3 - "$skill_file" <<'PYEOF'
import sys, re
content = open(sys.argv[1]).read()
m = re.search(r'^---\n(.*?)\n---', content, re.DOTALL)
if not m: print("configured triggers"); sys.exit(0)
fm = m.group(1)
tm = re.search(r'triggers:\s*\n((?:\s+\S.*\n)*)', fm)
if not tm: print("configured triggers"); sys.exit(0)
parts = []
pm = re.search(r'paths:\s*\[([^\]]*)\]', tm.group(0))
if pm:
    items = [x.strip().strip('"\'') for x in pm.group(1).split(',') if x.strip()]
    if items: parts.append("paths matching " + ", ".join(items))
km = re.search(r'keywords:\s*\[([^\]]*)\]', tm.group(0))
if km:
    items = [x.strip().strip('"\'') for x in km.group(1).split(',') if x.strip()]
    if items: parts.append("keywords: " + ", ".join(items))
tl = re.search(r'tools:\s*\[([^\]]*)\]', tm.group(0))
if tl:
    items = [x.strip().strip('"\'') for x in tl.group(1).split(',') if x.strip()]
    if items: parts.append("tools: " + ", ".join(items))
print("; ".join(parts) if parts else "configured triggers")
PYEOF
}

concatenate_from_manifest() {
  local agent="$1"
  local output_path="$2"
  local full_output="$(_install_root)/$output_path"

  echo "Generating $agent config (concatenate) → $output_path"
  mkdir -p "$(dirname "$full_output")"

  # Start with header
  cat "$OCTOPUS_DIR/agents/$agent/header.md" > "$full_output"

  # Append core files in order
  for core_file in "${CORE_FILES[@]}"; do
    echo "" >> "$full_output"
    cat "$OCTOPUS_DIR/$core_file" >> "$full_output"
  done

  # When rules are delivered natively (symlinked), append a reference section so the
  # assistant knows where to find them (RM-073). Mirrors the {{RULES}} injection in
  # generate_from_template.
  if [[ "$MANIFEST_CAP_RULES" == "true" && -n "$MANIFEST_DELIVERY_RULES_TARGET" ]]; then
    local rules_ref=""
    for rule in "${OCTOPUS_RULES[@]}"; do
      rules_ref+="- See ${MANIFEST_DELIVERY_RULES_TARGET}${rule}/ for ${rule} coding rules"$'\n'
    done
    if [[ -n "$rules_ref" ]]; then
      printf '\n## Coding Rules\n\n%s' "${rules_ref%$'\n'}" >> "$full_output"
    fi
  fi

  # Append rules (only if NOT delivered natively)
  if [[ "$MANIFEST_CAP_RULES" != "true" ]]; then
    for rule in "${OCTOPUS_RULES[@]}"; do
      local rule_dir="$OCTOPUS_DIR/rules/$rule"
      if [[ ! -d "$rule_dir" ]]; then continue; fi
      for rule_file in "$rule_dir"/*.md; do
        [[ -f "$rule_file" ]] || continue
        echo "" >> "$full_output"
        cat "$rule_file" >> "$full_output"
      done
    done

    # Append workspace rules (RM-069), then personal (RM-068), then project overrides.
    # Later content wins by position — project > personal > workspace > defaults.
    if [[ -n "$OCTOPUS_WORKSPACE_PATH" ]]; then
      for rule in "${OCTOPUS_RULES[@]}"; do
        local ws_rule_dir="$OCTOPUS_WORKSPACE_PATH/rules/$rule"
        [[ -d "$ws_rule_dir" ]] || continue
        for ws_file in "$ws_rule_dir"/*.local.md; do
          [[ -f "$ws_file" ]] || continue
          echo "" >> "$full_output"
          cat "$ws_file" >> "$full_output"
        done
      done
    fi

    # Append personal overrides from ~/.octopus/rules/ (RM-068), then project overrides.
    # Later content wins by position — project overrides take precedence over personal.
    local personal_rules="$HOME/.octopus/rules"
    local project_rules="$(_install_root)/.octopus/rules"
    for overrides_dir in "$personal_rules" "$project_rules"; do
      [[ "$overrides_dir" == "$project_rules" || "$overrides_dir" != "$project_rules" ]] || continue
      [[ -d "$overrides_dir" ]] || continue
      # Skip personal layer when install root IS home (user scope — they're the same dir)
      [[ "$overrides_dir" == "$personal_rules" && "$personal_rules" == "$project_rules" ]] && continue
      for rule in "${OCTOPUS_RULES[@]}"; do
        local override_dir="$overrides_dir/$rule"
        [[ -d "$override_dir" ]] || continue
        for local_file in "$override_dir"/*.local.md; do
          [[ -f "$local_file" ]] || continue
          echo "" >> "$full_output"
          cat "$local_file" >> "$full_output"
        done
      done
    done

    # Only inject language override when 'common' rule set is active
    if [[ " ${OCTOPUS_RULES[*]} " == *" common "* ]]; then
      # If language: is configured but no .octopus/rules/common/language.local.md exists,
      # generate the override inline (so concat agents also get explicit language rules)
      if [[ -n "$OCTOPUS_LANGUAGE_DOCS" || -n "$OCTOPUS_LANGUAGE_CODE" || -n "$OCTOPUS_LANGUAGE_UI" ]]; then
        if [[ ! -f "$(_install_root)/.octopus/rules/common/language.local.md" ]]; then
          local docs="${OCTOPUS_LANGUAGE_DOCS:-en}"
          local code="${OCTOPUS_LANGUAGE_CODE:-en}"
          local ui="${OCTOPUS_LANGUAGE_UI:-en}"
          {
            echo ""
            echo "# Language (Project Override)"
            echo ""
            echo "This file overrides \`language.md\` for this project."
            echo "Configured explicitly in \`.octopus.yml\`."
            echo ""
            echo "- **Documentation & deliverables** (specs, ADRs, commits, PRs): **${docs}**"
            echo "- **Code comments**: **${code}**"
            echo "- **Code identifiers** (function/class/variable names): **en** (always English)"
            echo "- **User-facing content** (UI, messages, copy): **${ui}**"
            echo ""
            echo "Conversation language does NOT influence these rules."
          } >> "$full_output"
        fi
      fi
    fi
  fi

  # Append skills (only if NOT delivered natively)
  if [[ "$MANIFEST_CAP_SKILLS" != "true" ]]; then
    for skill in "${OCTOPUS_SKILLS[@]}"; do
      local skill_file="$OCTOPUS_DIR/skills/$skill/SKILL.md"
      [[ -f "$skill_file" ]] || continue
      if _skill_has_triggers "$skill" && ! _skill_triggers_match "$skill"; then
        local summary
        summary=$(_skill_triggers_summary "$skill")
        {
          echo ""
          echo "# ${skill} (inactive — triggers not matched at setup)"
          echo "Activate when: ${summary}."
          echo "Full protocol: read \`octopus/skills/${skill}/SKILL.md\` if conditions arise."
        } >> "$full_output"
      else
        echo "" >> "$full_output"
        cat "$skill_file" >> "$full_output"
      fi
    done
  fi

  # Append commands section (only if NOT delivered natively)
  if [[ "$MANIFEST_CAP_COMMANDS" != "true" ]]; then
    append_commands_section "$full_output"
  fi
}

generate_main_output() {
  local agent="$1"
  local output_path="${OCTOPUS_AGENT_OUTPUT[$agent]:-$MANIFEST_OUTPUT}"

  if [[ -z "$output_path" ]]; then
    echo "WARNING: No output path defined for agent '$agent'. Skipping."
    return
  fi

  if [[ "$MANIFEST_CONTENT_MODE" == "template" ]]; then
    generate_from_template "$agent" "$output_path"
  else
    concatenate_from_manifest "$agent" "$output_path"
  fi
}

# Generates language.local.md in a rules directory if language is configured.
# Priority: .octopus/rules/common/language.local.md file > language: config > nothing
_generate_language_local() {
  local target_dir="$1"

  # Priority 1: project .octopus/rules/common/language.local.md
  local project_override="$(_install_root)/.octopus/rules/common/language.local.md"
  if [[ -f "$project_override" ]]; then
    cp "$project_override" "$target_dir/language.local.md"
    echo "  -> language.local.md (from .octopus/rules/common/)"
    return
  fi

  # Priority 2: generate from language: config in .octopus.yml
  if [[ -n "$OCTOPUS_LANGUAGE_DOCS" || -n "$OCTOPUS_LANGUAGE_CODE" || -n "$OCTOPUS_LANGUAGE_UI" ]]; then
    local docs="${OCTOPUS_LANGUAGE_DOCS:-en}"
    local code="${OCTOPUS_LANGUAGE_CODE:-en}"
    local ui="${OCTOPUS_LANGUAGE_UI:-en}"
    cat > "$target_dir/language.local.md" << 'LANGEOF'
# Language (Project Override)

This file overrides `language.md` for this project.
Configured explicitly in `.octopus.yml`.
LANGEOF
    cat >> "$target_dir/language.local.md" << LANGEOF

- **Documentation & deliverables** (specs, ADRs, commits, PRs): **${docs}**
- **Code comments**: **${code}**
- **Code identifiers** (function/class/variable names): **en** (always English)
- **User-facing content** (UI, messages, copy): **${ui}**

Conversation language does NOT influence these rules.
LANGEOF
    echo "  -> language.local.md (generated from language: config)"
    return
  fi

  # No override — language.md detection rule is sufficient, no .local.md needed
}

# Returns the destination filename for a rule file symlink.
# With instructions_ext=true, renames foo.md → foo.instructions.md
# and foo.local.md → foo.local.instructions.md (preserving .local. infix).
_rules_dest_name() {
  local basename="$1"
  local instructions_ext="$2"
  if [[ "$instructions_ext" == "true" ]]; then
    # Replace trailing .md with .instructions.md
    echo "${basename%.md}.instructions.md"
  else
    echo "$basename"
  fi
}

deliver_rules() {
  local agent="$1"
  if [[ "$MANIFEST_CAP_RULES" != "true" ]]; then return; fi
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would symlink rules → $MANIFEST_DELIVERY_RULES_TARGET (${OCTOPUS_RULES[*]:-none})"
    return 0
  fi

  local method="$MANIFEST_DELIVERY_RULES_METHOD"
  local target="$(_install_root)/$MANIFEST_DELIVERY_RULES_TARGET"

  if [[ "$method" == "symlink" ]]; then
    local use_instructions_ext="${MANIFEST_DELIVERY_RULES_INSTRUCTIONS_EXT:-false}"
    echo "Generating rules symlinks for $agent..."
    rm -rf "$target"
    mkdir -p "$target"
    for rule in "${OCTOPUS_RULES[@]}"; do
      local source_dir="$OCTOPUS_DIR/rules/$rule"
      if [[ ! -d "$source_dir" ]]; then
        echo "  WARNING: Rules directory '$source_dir' not found. Skipping."
        continue
      fi
      mkdir -p "$target/$rule"
      for f in "$source_dir"/*.md; do
        [[ -f "$f" ]] || continue
        # RM-118: on-demand rules (e.g. the heavy exceptions gate) are delivered
        # to .claude/core/ instead of the always-loaded rules dir, for agents
        # that support on-demand core delivery (deliver_core picks them up).
        if [[ -n "$MANIFEST_DELIVERY_CORE_METHOD" ]] && _is_on_demand_rule "$rule/$(basename "$f")"; then
          continue
        fi
        local dest_name
        dest_name="$(_rules_dest_name "$(basename "$f")" "$use_instructions_ext")"
        ln -sf "$f" "$target/$rule/$dest_name"
      done
      # Symlink workspace rules from $OCTOPUS_WORKSPACE_PATH/rules/$rule/ (RM-069).
      # Applied after Octopus defaults but before personal/project overrides.
      if [[ -n "$OCTOPUS_WORKSPACE_PATH" ]]; then
        local workspace_rule_dir="$OCTOPUS_WORKSPACE_PATH/rules/$rule"
        if [[ -d "$workspace_rule_dir" ]]; then
          for f in "$workspace_rule_dir"/*.local.md; do
            [[ -f "$f" ]] || continue
            local dest_name
            dest_name="$(_rules_dest_name "$(basename "$f")" "$use_instructions_ext")"
            ln -sf "$f" "$target/$rule/$dest_name"
          done
        fi
      fi
      # Symlink personal overrides from ~/.octopus/rules/$rule/ (RM-068).
      # Applied before project overrides so project wins on conflict.
      local personal_dir="$HOME/.octopus/rules/$rule"
      local project_override_dir="$(_install_root)/.octopus/rules/$rule"
      if [[ -d "$personal_dir" && "$personal_dir" != "$project_override_dir" ]]; then
        for f in "$personal_dir"/*.local.md; do
          [[ -f "$f" ]] || continue
          local dest_name
          dest_name="$(_rules_dest_name "$(basename "$f")" "$use_instructions_ext")"
          ln -sf "$f" "$target/$rule/$dest_name"
        done
      fi
      # Symlink project-level .local.md overrides from .octopus/rules/$rule/.
      # These overwrite personal overrides for the same filename.
      if [[ -d "$project_override_dir" ]]; then
        for f in "$project_override_dir"/*.local.md; do
          [[ -f "$f" ]] || continue
          local dest_name
          dest_name="$(_rules_dest_name "$(basename "$f")" "$use_instructions_ext")"
          ln -sf "$f" "$target/$rule/$dest_name"
        done
      fi
      echo "  -> ${MANIFEST_DELIVERY_RULES_TARGET}$rule/ (per-file symlinks)"
      # Generate language.local.md for the common rule directory
      if [[ "$rule" == "common" ]]; then
        _generate_language_local "$target/$rule"
      fi
    done
  fi
}

declare -a KNOWLEDGE_MODULES=()         # resolved modules after discover_knowledge()

deliver_skills() {
  local agent="$1"
  if [[ "$MANIFEST_CAP_SKILLS" != "true" ]]; then return; fi
  # No early-return on an empty skill set: we still wipe-and-rebuild the target
  # so a manifest that dropped all its skills doesn't leave stale symlinks behind
  # (matches deliver_rules, which already prunes on empty).
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would symlink skills → $MANIFEST_DELIVERY_SKILLS_TARGET (${OCTOPUS_SKILLS[*]:-none})"
    return 0
  fi

  local method="$MANIFEST_DELIVERY_SKILLS_METHOD"
  local target="$(_install_root)/$MANIFEST_DELIVERY_SKILLS_TARGET"

  if [[ "$method" == "symlink" ]]; then
    echo "Generating skills symlinks for $agent..."
    rm -rf "$target"
    mkdir -p "$target"
    for skill in ${OCTOPUS_SKILLS[@]+"${OCTOPUS_SKILLS[@]}"}; do
      local source_dir="$OCTOPUS_DIR/skills/$skill"
      if [[ ! -d "$source_dir" ]]; then
        echo "  WARNING: Skill directory '$source_dir' not found. Skipping."
        continue
      fi
      ln -s "$source_dir" "$target/$skill"
      echo "  -> ${MANIFEST_DELIVERY_SKILLS_TARGET}$skill"
    done
  fi
}

# RM-119 — deliver the heavy core reference files (commit-conventions,
# pr-workflow, task-management, architecture) on demand instead of inlining
# them into every session's CLAUDE.md. Only the lightweight pointer
# (core/guidelines.md) stays inline. Native (template) agents reference the
# delivered files; concatenate agents keep inlining all CORE_FILES and do not
# declare core delivery, so this is a no-op for them.
deliver_core() {
  local agent="$1"
  [[ -n "$MANIFEST_DELIVERY_CORE_METHOD" ]] || return
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would symlink core reference files → $MANIFEST_DELIVERY_CORE_TARGET"
    return 0
  fi

  local method="$MANIFEST_DELIVERY_CORE_METHOD"
  local target="$(_install_root)/$MANIFEST_DELIVERY_CORE_TARGET"

  if [[ "$method" == "symlink" ]]; then
    echo "Generating core reference symlinks for $agent..."
    rm -rf "$target"
    mkdir -p "$target"
    for core_file in "${CORE_FILES[@]}"; do
      [[ "$core_file" == "core/guidelines.md" ]] && continue
      local src="$OCTOPUS_DIR/$core_file"
      [[ -f "$src" ]] || continue
      ln -s "$src" "$target/$(basename "$core_file")"
      echo "  -> ${MANIFEST_DELIVERY_CORE_TARGET}$(basename "$core_file")"
    done
    # RM-118: on-demand rules ride the same delivery (skipped by deliver_rules).
    for rule_rel in "${ON_DEMAND_RULES[@]}"; do
      local src="$OCTOPUS_DIR/rules/$rule_rel"
      [[ -f "$src" ]] || continue
      ln -s "$src" "$target/$(basename "$rule_rel")"
      echo "  -> ${MANIFEST_DELIVERY_CORE_TARGET}$(basename "$rule_rel")"
    done
  fi
}

# RM-118 — rule files delivered on demand (.claude/core/) rather than always
# loaded. Rule-relative paths (e.g. "common/exceptions.md").
ON_DEMAND_RULES=(
  "common/exceptions.md"
)
_is_on_demand_rule() {
  local needle="$1" r
  for r in "${ON_DEMAND_RULES[@]}"; do [[ "$r" == "$needle" ]] && return 0; done
  return 1
}

discover_knowledge() {
  KNOWLEDGE_MODULES=()
  local knowledge_dir="$(_install_root)/$OCTOPUS_KNOWLEDGE_DIR"
  [[ "$OCTOPUS_KNOWLEDGE_ENABLED" != "true" ]] && return
  [[ ! -d "$knowledge_dir" ]] && { echo "  WARNING: knowledge: enabled but no ${OCTOPUS_KNOWLEDGE_DIR}/ directory found."; return; }

  if [[ "$OCTOPUS_KNOWLEDGE_MODE" == "auto" ]]; then
    for dir in "$knowledge_dir"/*/; do
      [[ ! -d "$dir" ]] && continue
      local name; name=$(basename "$dir")
      [[ "$name" == _* ]] && continue
      KNOWLEDGE_MODULES+=("$name")
    done
  else
    for mod in "${OCTOPUS_KNOWLEDGE_LIST[@]}"; do
      if [[ -d "$knowledge_dir/$mod" ]]; then
        KNOWLEDGE_MODULES+=("$mod")
      else
        echo "  WARNING: Knowledge module '$mod' not found in ${OCTOPUS_KNOWLEDGE_DIR}/. Skipping."
      fi
    done
  fi
}

assemble_knowledge() {
  local role="${1:-}"
  local knowledge_dir="$(_install_root)/$OCTOPUS_KNOWLEDGE_DIR"
  local content=""

  local -a modules_for_role=()
  if [[ -n "$role" && -n "${OCTOPUS_KNOWLEDGE_ROLES[$role]:-}" ]]; then
    IFS=',' read -ra modules_for_role <<< "${OCTOPUS_KNOWLEDGE_ROLES[$role]}"
  else
    modules_for_role=("${KNOWLEDGE_MODULES[@]}")
  fi

  for mod in "${modules_for_role[@]}"; do
    local mod_dir="$knowledge_dir/$mod"
    [[ ! -d "$mod_dir" ]] && continue
    content+=$'\n'"# Knowledge: ${mod}"$'\n\n'
    while IFS= read -r md_file; do
      local fname; fname=$(basename "$md_file")
      [[ "$fname" == "INDEX.md" ]] && continue
      content+="$(cat "$md_file")"
      content+=$'\n\n'
    done < <(find "$mod_dir" -name '*.md' -type f | sort)
  done

  echo "$content"
}

deliver_knowledge() {
  local agent="$1"
  [[ ${#KNOWLEDGE_MODULES[@]} -eq 0 ]] && return
  [[ "$MANIFEST_CAP_KNOWLEDGE" != "true" ]] && return
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would symlink knowledge → $MANIFEST_DELIVERY_KNOWLEDGE_TARGET"
    return 0
  fi

  local method="$MANIFEST_DELIVERY_KNOWLEDGE_METHOD"
  # Strip trailing slash so ln -s works correctly
  local target; target="${PROJECT_ROOT}/${MANIFEST_DELIVERY_KNOWLEDGE_TARGET%/}"

  if [[ "$method" == "symlink" ]]; then
    echo "Generating knowledge symlink for $agent..."
    mkdir -p "$(dirname "$target")"
    rm -rf "$target"
    ln -s "$(_install_root)/$OCTOPUS_KNOWLEDGE_DIR" "$target"
    echo "  → ${MANIFEST_DELIVERY_KNOWLEDGE_TARGET} -> ${OCTOPUS_KNOWLEDGE_DIR}/"
  fi
}

generate_knowledge_index() {
  local knowledge_dir="$(_install_root)/$OCTOPUS_KNOWLEDGE_DIR"
  [[ "$OCTOPUS_KNOWLEDGE_ENABLED" != "true" && ${#KNOWLEDGE_MODULES[@]} -eq 0 ]] && return
  [[ ! -d "$knowledge_dir" ]] && return
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would write: $OCTOPUS_KNOWLEDGE_DIR/INDEX.md"
    return 0
  fi

  local index_file="$knowledge_dir/INDEX.md"

  cat > "$index_file" << 'HEADER'
# Knowledge Index

<!--
  Auto-generated by Octopus setup.sh — do not edit manually.
  Routing table for AI agents — consult this file to find relevant domain knowledge.
-->

## Domain Map

| Domain | Path | Files | Status |
|---|---|---|---|
HEADER

  if [[ ${#KNOWLEDGE_MODULES[@]} -eq 0 ]]; then
    echo "| _none configured_ | \`${OCTOPUS_KNOWLEDGE_DIR}/\` | 0 | Pending |" >> "$index_file"
  else
    for mod in "${KNOWLEDGE_MODULES[@]}"; do
      local mod_dir="$knowledge_dir/$mod"
      local file_count
      file_count=$(find "$mod_dir" -name '*.md' -type f | wc -l | tr -d ' ')
      echo "| ${mod} | \`${OCTOPUS_KNOWLEDGE_DIR}/${mod}/\` | ${file_count} | Active |" >> "$index_file"
    done
  fi

  cat >> "$index_file" << 'FOOTER'

## How to Use

1. **Before a task**: Read this index, then load the relevant domain's files
2. **During a task**: If you discover new patterns, add to `knowledge.md` or `hypotheses.md`
3. **After a task**: Update knowledge files with confirmed findings

If no active modules are listed yet, create a domain from `knowledge/_template/`
and re-run `setup.sh`.
FOOTER

  echo "  → ${OCTOPUS_KNOWLEDGE_DIR}/INDEX.md (auto-generated)"
}

deliver_hooks() {
  local agent="$1"
  if [[ "$MANIFEST_CAP_HOOKS" != "true" ]]; then return; fi
  if [[ "$OCTOPUS_HOOKS" == "false" ]]; then return; fi
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would merge hooks → $MANIFEST_DELIVERY_HOOKS_TARGET"
    return 0
  fi

  local method="$MANIFEST_DELIVERY_HOOKS_METHOD"

  if [[ "$method" == "settings_json" ]]; then
    local settings_file="$(_install_root)/$MANIFEST_DELIVERY_HOOKS_TARGET"
    local hooks_template="$OCTOPUS_DIR/hooks/hooks.json"

    if [[ ! -f "$hooks_template" || ! -f "$settings_file" ]]; then
      echo "WARNING: hooks.json or settings.json not found. Skipping hooks for $agent."
      return
    fi

    echo "Injecting hooks into $MANIFEST_DELIVERY_HOOKS_TARGET for $agent..."

    local local_hooks_path="$(_install_root)/.octopus/hooks/hooks.local.json"
    local local_hooks_arg=""
    [[ -f "$local_hooks_path" ]] && local_hooks_arg="$local_hooks_path"

    local cli_cache_root="${OCTOPUS_CLI_CACHE_ROOT:-$HOME/.octopus-cli}"

    # Prints how the hook paths were written: "portable" or "literal". "$HOME"
    # is only expanded by an agent that runs hook commands through a shell —
    # declared in its manifest as `hooks_via_shell` (ADR-011: capabilities, not
    # names); the others keep literal paths.
    local hook_paths
    hook_paths="$(OCTOPUS_HOOKS_VIA_SHELL="$([[ "$MANIFEST_CAP_HOOKS_VIA_SHELL" == true ]] && echo 1)" python3 - "$settings_file" "$hooks_template" "${OCTOPUS_DISABLED_HOOKS:-}" "$OCTOPUS_DIR" "${OCTOPUS_RULES[*]:-}" "$local_hooks_arg" "$cli_cache_root" << 'PYEOF'
import json, os, sys

settings_path, hooks_path, disabled, install_root, active_stacks_str, local_hooks_path, cli_cache_root = sys.argv[1:8]
active_stacks = set(active_stacks_str.split()) if active_stacks_str.strip() else set()
# Normalized because it is compared against pwd-derived paths below: a trailing
# slash or a "/./" in the env override would silently revert hook delivery to
# pre-RM-188 pinned paths, with nothing reporting it.
cli_cache_root = os.path.normpath(cli_cache_root)

with open(settings_path) as f:
    settings = json.load(f)
with open(hooks_path) as f:
    hooks = json.load(f)

# Apply project-level override: hooks in hooks.local.json replace matching ids in defaults.
if local_hooks_path and os.path.isfile(local_hooks_path):
    with open(local_hooks_path) as f:
        local_hooks = json.load(f)
    for event_type, local_entries in local_hooks.items():
        default_entries = hooks.get(event_type, [])
        override_by_id = {
            h["id"]: (ei, hi, h)
            for ei, entry in enumerate(default_entries)
            for hi, h in enumerate(entry.get("hooks", []))
            if h.get("id")
        }
        for local_entry in local_entries:
            for local_hook in local_entry.get("hooks", []):
                lid = local_hook.get("id")
                if lid and lid in override_by_id:
                    ei, hi, _ = override_by_id[lid]
                    default_entries[ei]["hooks"][hi] = local_hook
                else:
                    default_entries.append(local_entry)
        hooks[event_type] = default_entries

# Filter disabled hooks (comma-separated list from env).
if disabled:
    disabled_set = set(d.strip() for d in disabled.split(",") if d.strip())
    for event_type in list(hooks.keys()):
        new_entries = []
        for entry in hooks[event_type]:
            filtered = [h for h in entry.get("hooks", []) if h.get("id", "") not in disabled_set]
            if filtered:
                new_entries.append({**entry, "hooks": filtered})
        hooks[event_type] = new_entries

# Filter by stacks: hooks with a "stacks" field are only injected when at least
# one of their stacks is active. Hooks without "stacks" are always injected.
if active_stacks:
    for event_type in list(hooks.keys()):
        new_entries = []
        for entry in hooks[event_type]:
            filtered = []
            for h in entry.get("hooks", []):
                hook_stacks = h.get("stacks")
                if hook_stacks is None or any(s in active_stacks for s in hook_stacks):
                    filtered.append(h)
            if filtered:
                new_entries.append({**entry, "hooks": filtered})
        hooks[event_type] = new_entries

# Strip internal-only "stacks" field before writing to settings.json.
for event_type, entries in hooks.items():
    for entry in entries:
        for hook in entry.get("hooks", []):
            hook.pop("stacks", None)

# Rewrite relative "octopus/hooks/..." paths to absolute paths so Claude Code
# can execute them regardless of its current working directory. Prefer the
# version-independent `current` link over the versioned cache entry (RM-188):
# a pinned path dies the moment that release leaves the cache, taking every
# hook in the project with it, and only a re-run of `octopus setup` in that
# repo would have healed it.
#
# The link is used only when it actually resolves to this install root. Two
# cases keep the literal path, and it is worth being precise about which:
#   * A LOCKFILE-PINNED repo. install_root is cache/<pinned> while `current`
#     names a different release, so borrowing the link would deliver another
#     tree's hooks. This is the case that carries the guard.
#   * An install root outside the cache entirely — `bash setup.sh` run from a
#     working tree, which is the contributor path.
# A dev checkout registered via `octopus install` does NOT keep the literal
# path: it is cached as cache/<version> -> <working tree>, both sides of the
# realpath comparison resolve to that tree, and the hooks are delivered
# through `current`. They still reach the developer's tree, via two hops.
def _resolve_hook_root():
    # normpath both sides: on Windows the args arrive as C:/... (MSYS converts
    # them for native Python) and normpath flips the separators to backslashes.
    if os.path.normpath(os.path.dirname(os.path.dirname(install_root))) != cli_cache_root:
        return install_root
    current = os.path.join(cli_cache_root, "current")
    if os.path.realpath(current) != os.path.realpath(install_root):
        return install_root
    return current

hook_root = _resolve_hook_root()

# Delivered through the DEFAULT cache's `current` link, a hook is written as
# "$HOME/.octopus-cli/current/hooks/..." and expanded by the shell Claude Code
# runs it in. Git Bash, WSL, Linux and macOS sharing one settings.json then each
# resolve their OWN install. A literal path only works in the shell that ran
# setup — reproduced on Windows: a setup run from WSL wrote /home/<u>/... and
# all 18 hooks failed (exit 127) for native Claude Code on the same project.
# Quoted, because Windows home directories routinely contain spaces. Same rule
# as cli/lib/hooks.sh's _hooks_portable_root (git hooks): default cache only —
# neither cache-root override set — and only for an agent that runs hooks
# through a shell.
HOME_ROOT = '"$HOME/.octopus-cli/current'
portable = (
    os.environ.get("OCTOPUS_HOOKS_VIA_SHELL") == "1"
    and not os.environ.get("OCTOPUS_CLI_CACHE_ROOT")
    and not os.environ.get("OCTOPUS_CACHE_ROOT")
    and hook_root == os.path.join(cli_cache_root, "current")
)

for event_type, entries in hooks.items():
    for entry in entries:
        for hook in entry.get("hooks", []):
            cmd = hook.get("command", "")
            if cmd.startswith("octopus/hooks/"):
                rel = cmd[len("octopus/"):]
                hook["command"] = (HOME_ROOT + "/" + rel + '"') if portable else (hook_root + "/" + rel)

# Octopus owns any hook it installs. On each setup run we DROP previously-
# installed Octopus hooks and re-add the current set, leaving user-added hooks
# untouched. Matching by path prefix (not just id) also prunes hooks that were
# removed or renamed between versions. Two prefixes are owned: the root this
# setup delivers from, and the CLI cache root — the latter so a run from a dev
# checkout still clears the ".../cache/vX.Y.Z/hooks/..." paths a released
# install left behind, and so the pre-RM-188 pinned paths are cleaned up on the
# first setup after the upgrade.
owned_prefixes = tuple(p + os.sep for p in {os.path.dirname(install_root), cli_cache_root})
incoming_ids = {
    h.get("id")
    for matchers in hooks.values()
    for m in matchers
    for h in m.get("hooks", [])
    if h.get("id")
}

def _is_octopus_hook(hook):
    cmd = hook.get("command", "")
    return cmd.startswith(owned_prefixes) or cmd.startswith(HOME_ROOT) or hook.get("id") in incoming_ids

existing = settings.get("hooks", {})
for event_type, new_matchers in hooks.items():
    kept_matchers = []
    for m in existing.get(event_type, []):
        survivors = [h for h in m.get("hooks", []) if not _is_octopus_hook(h)]
        if survivors:
            kept_matchers.append({**m, "hooks": survivors})
    kept_matchers.extend(new_matchers)
    existing[event_type] = kept_matchers
settings["hooks"] = existing
with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
print("portable" if portable else "literal")
PYEOF
)" || return $?
    echo "  -> Hooks injected into $MANIFEST_DELIVERY_HOOKS_TARGET"

    # Hook commands above are absolute POSIX paths tied to whichever shell ran
    # this setup (WSL, Git Bash, native Linux/macOS...). A different shell
    # reading the same settings.json later (e.g. native Windows Claude Code
    # after installing from WSL) can't resolve them, and fails before any
    # Octopus code runs — so this is the only reliable place to catch drift.
    local env_marker="$(_install_root)/.octopus/setup-env"
    local current_env prev_env
    current_env="$(_octopus_host_env)"
    prev_env="$(cat "$env_marker" 2>/dev/null || true)"
    # $HOME-relative hook paths resolve in every shell, so there is no drift then.
    if [[ "$hook_paths" != portable && -n "$prev_env" && "$prev_env" != "$current_env" ]]; then
      echo "WARNING: Hooks were last generated for '$prev_env' and this setup ran under '$current_env' — $MANIFEST_DELIVERY_HOOKS_TARGET now points at $current_env paths. If you also run Claude Code from $prev_env against this project, its hooks will fail until you re-run 'octopus setup' (or 'octopus hooks install') from there too."
    fi
    mkdir -p "$(dirname "$env_marker")" && printf '%s' "$current_env" > "$env_marker"
  fi
}

deliver_permissions() {
  local agent="$1"
  if [[ "$OCTOPUS_PERMISSIONS_MODE" == "" ]]; then return; fi
  if [[ "$MANIFEST_DELIVERY_HOOKS_METHOD" != "settings_json" ]]; then return; fi
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would merge permissions → $MANIFEST_DELIVERY_HOOKS_TARGET"
    return 0
  fi

  local settings_file="$(_install_root)/$MANIFEST_DELIVERY_HOOKS_TARGET"

  if [[ ! -f "$settings_file" ]]; then
    echo "WARNING: settings.json not found at $MANIFEST_DELIVERY_HOOKS_TARGET. Skipping permissions for $agent."
    return
  fi

  # Only Claude's settings.json has a top-level "permissions" field with allow/deny lists.
  # OpenCode uses a different schema ("permission" singular, per-tool mode strings) that is
  # incompatible with this allow/deny list model — skip it.
  if [[ "$agent" != "claude" ]]; then return; fi

  # Build allow/deny arrays: use defaults when mode is "defaults", explicit lists otherwise
  local allow_json="[]"
  local deny_json="[]"

  if [[ "$OCTOPUS_PERMISSIONS_MODE" == "defaults" ]]; then
    # Detect language from OCTOPUS_RULES
    local has_node="false"
    for rule in "${OCTOPUS_RULES[@]}"; do
      if [[ "$rule" == "typescript" || "$rule" == "node" ]]; then
        has_node="true"
        break
      fi
    done

    if [[ "$has_node" == "true" ]]; then
      allow_json='["Bash(git *)", "Bash(gh *)", "Bash(bun run *)", "Bash(npm run *)", "Bash(npx *)"]'
    else
      allow_json='["Bash(git *)", "Bash(gh *)"]'
    fi
  else
    # Build JSON arrays from explicit allow/deny lists
    allow_json=$(python3 -c "
import json, sys
items = sys.argv[1:]
print(json.dumps(items))
" "${OCTOPUS_PERMISSIONS_ALLOW[@]+"${OCTOPUS_PERMISSIONS_ALLOW[@]}"}")
    deny_json=$(python3 -c "
import json, sys
items = sys.argv[1:]
print(json.dumps(items))
" "${OCTOPUS_PERMISSIONS_DENY[@]+"${OCTOPUS_PERMISSIONS_DENY[@]}"}")
  fi

  echo "Injecting permissions into $MANIFEST_DELIVERY_HOOKS_TARGET for $agent..."

  python3 - "$settings_file" "$allow_json" "$deny_json" << 'PYEOF'
import json, sys

settings_path, allow_json, deny_json = sys.argv[1], sys.argv[2], sys.argv[3]

with open(settings_path) as f:
    settings = json.load(f)

allow_new = json.loads(allow_json)
deny_new = json.loads(deny_json)

perms = settings.setdefault("permissions", {})

# Merge allow list (dedup, preserve order)
existing_allow = perms.get("allow", [])
merged_allow = list(existing_allow)
for entry in allow_new:
    if entry not in merged_allow:
        merged_allow.append(entry)
if merged_allow:
    perms["allow"] = merged_allow
elif "allow" in perms:
    del perms["allow"]

# Merge deny list (dedup, preserve order)
existing_deny = perms.get("deny", [])
merged_deny = list(existing_deny)
for entry in deny_new:
    if entry not in merged_deny:
        merged_deny.append(entry)
if merged_deny:
    perms["deny"] = merged_deny
elif "deny" in perms:
    del perms["deny"]

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
PYEOF
  echo "  → Permissions injected into $MANIFEST_DELIVERY_HOOKS_TARGET"
}

deliver_effort_level() {
  local agent="$1"
  if [[ -z "$OCTOPUS_EFFORT_LEVEL" ]]; then return; fi
  if [[ "$agent" != "claude" ]]; then return; fi
  if [[ "$MANIFEST_DELIVERY_HOOKS_METHOD" != "settings_json" ]]; then return; fi
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would set effortLevel=$OCTOPUS_EFFORT_LEVEL → $MANIFEST_DELIVERY_HOOKS_TARGET"
    return 0
  fi

  local settings_file="$(_install_root)/$MANIFEST_DELIVERY_HOOKS_TARGET"

  if [[ ! -f "$settings_file" ]]; then
    echo "WARNING: settings.json not found at $MANIFEST_DELIVERY_HOOKS_TARGET. Skipping effortLevel for $agent."
    return
  fi

  echo "Injecting effortLevel into $MANIFEST_DELIVERY_HOOKS_TARGET for $agent..."

  python3 - "$settings_file" "$OCTOPUS_EFFORT_LEVEL" << 'PYEOF' || return $?
import json, sys

settings_path, effort_level = sys.argv[1], sys.argv[2]

valid = {"low", "medium", "high", "xhigh", "max"}
if effort_level not in valid:
    print(f"ERROR: Invalid effortLevel '{effort_level}'. Valid values: {sorted(valid)}", file=sys.stderr)
    sys.exit(1)

with open(settings_path) as f:
    settings = json.load(f)

settings["effortLevel"] = effort_level

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
PYEOF
  echo "  → effortLevel=${OCTOPUS_EFFORT_LEVEL} injected into $MANIFEST_DELIVERY_HOOKS_TARGET"
}

# RM-011/012/013/014/015 — writes Boris-tip manifest fields into the delivered
# Claude settings.json. Only keys known to be accepted by Claude Code's
# settings.json schema are written; experimental fields (worktree, autoMemory,
# autoDream, sandbox) are intentionally dropped here until CC officially
# documents them — the related features still ship (dream subagent, batch
# skill, etc.), they just don't pollute settings.json with unrecognized keys.
# `permissionMode=auto` is normalized to `default` because CC rejects "auto".
deliver_boris_settings() {
  local agent="$1"
  if [[ "$agent" != "claude" ]]; then return; fi
  if [[ "$MANIFEST_DELIVERY_HOOKS_METHOD" != "settings_json" ]]; then return; fi

  # Whitelist the keys that are known-safe in Claude Code's settings.json.
  # Normalize permissionMode=auto to the closest valid value ("default").
  local -a pairs=()
  if [[ -n "$OCTOPUS_PERMISSION_MODE" ]]; then
    local pm="$OCTOPUS_PERMISSION_MODE"
    case "$pm" in
      auto|"") pm="default" ;;
    esac
    pairs+=("permissionMode:str:$pm")
  fi
  [[ -n "$OCTOPUS_OUTPUT_STYLE"    ]] && pairs+=("outputStyle:str:$OCTOPUS_OUTPUT_STYLE")

  if [[ ${#pairs[@]} -eq 0 ]]; then return; fi

  local settings_file="$(_install_root)/$MANIFEST_DELIVERY_HOOKS_TARGET"
  if [[ ! -f "$settings_file" ]]; then
    echo "WARNING: settings.json not found at $MANIFEST_DELIVERY_HOOKS_TARGET. Skipping Boris settings for $agent."
    return
  fi

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would inject boris-tip settings (${pairs[*]}) → $MANIFEST_DELIVERY_HOOKS_TARGET"
    return 0
  fi

  echo "Injecting Boris-tip settings into $MANIFEST_DELIVERY_HOOKS_TARGET for $agent..."

  python3 - "$settings_file" "${pairs[@]}" <<'PYEOF'
import json, sys

settings_path, *entries = sys.argv[1], *sys.argv[2:]
with open(settings_path) as f:
    settings = json.load(f)

for entry in entries:
    key, kind, value = entry.split(":", 2)
    if kind == "bool":
        settings[key] = (value.lower() == "true")
    else:
        settings[key] = value

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
PYEOF

  for pair in "${pairs[@]}"; do
    local k="${pair%%:*}"
    local v="${pair##*:}"
    echo "  → $k=$v injected into $MANIFEST_DELIVERY_HOOKS_TARGET"
  done
}

# RM-013 — Delivers the dream subagent (memory consolidator) to Claude's
# native agents directory when `dream: true` is set. The file ships alongside
# normal role templates but lives under agents/claude/agents/ because it is
# Claude-specific (no other assistant has persistent memory).
deliver_dream_subagent() {
  local agent="$1"
  if [[ "$agent" != "claude" ]]; then return; fi
  if [[ "$OCTOPUS_DREAM" != "true" ]]; then return; fi

  local source="$OCTOPUS_DIR/agents/claude/agents/dream.md"
  if [[ ! -f "$source" ]]; then
    echo "WARNING: dream subagent template not found at $source. Skipping."
    return
  fi

  local target_dir="$(_install_root)/${MANIFEST_DELIVERY_AGENTS_TARGET:-.claude/agents/}"
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would copy dream subagent → ${MANIFEST_DELIVERY_AGENTS_TARGET}dream.md"
    return 0
  fi
  mkdir -p "$target_dir"
  cp "$source" "$target_dir/dream.md"
  echo "  → ${MANIFEST_DELIVERY_AGENTS_TARGET}dream.md (RM-013)"
}

# RM-016 — Scaffolds .github/workflows/claude.yml from the bundled template so
# repositories get Boris's "Claude Code in CI" pattern with one manifest flag.
deliver_github_action() {
  local agent="$1"
  if [[ "$agent" != "claude" ]]; then return; fi
  if [[ "$OCTOPUS_GITHUB_ACTION" != "true" ]]; then return; fi

  local template="$OCTOPUS_DIR/templates/github-actions/claude.yml"
  local target_dir="$(_install_root)/.github/workflows"
  local target="$target_dir/claude.yml"

  if [[ ! -f "$template" ]]; then
    echo "WARNING: GitHub Action template not found at $template. Skipping."
    return
  fi

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would scaffold .github/workflows/claude.yml (RM-016)"
    return 0
  fi
  mkdir -p "$target_dir"
  if [[ -f "$target" ]]; then
    echo "  → .github/workflows/claude.yml already exists; leaving intact (delete to regenerate)"
    return
  fi

  cp "$template" "$target"
  echo "  → .github/workflows/claude.yml scaffolded (RM-016)"
}

# Auto-deliver the `.editorconfig` baseline for .NET projects so the
# post-tool-use auto-format hook actually has rules to enforce.
#
# Targeting follows the canonical .NET convention: place the file next to
# the solution (or, if no .sln exists, at the common ancestor of all
# .csproj). This makes the delivery work in monorepos where the solution
# lives in a subdirectory and a nested `root = true` editorconfig would
# otherwise shadow a repo-root file.
#
# Conservative by design:
#   - skips if the repo has no .csproj / .sln (not a .NET project)
#   - skips silently for any target dir that already has .editorconfig
#   - never edits an existing file
deliver_dotnet_editorconfig() {
  local agent="$1"
  # Run once per setup — pick the first agent in the pipeline.
  if [[ "$agent" != "claude" ]]; then return; fi

  local install_root="$(_install_root)"
  local template="$OCTOPUS_DIR/templates/dotnet/editorconfig"

  if [[ ! -f "$template" ]]; then
    return  # template missing — nothing to deliver
  fi

  # Common find exclusions for .NET tree walks.
  local find_excludes=(
    -not -path "*/node_modules/*"
    -not -path "*/.git/*"
    -not -path "*/bin/*"
    -not -path "*/obj/*"
  )

  # 1. Locate solution dirs (preferred targets).
  local -a target_dirs=()
  while IFS= read -r sln; do
    [[ -n "$sln" ]] && target_dirs+=("$(dirname "$sln")")
  done < <(find "$install_root" -maxdepth 5 -type f -name "*.sln" "${find_excludes[@]}" 2>/dev/null | sort -u)

  # 2. No .sln? Fall back to .csproj — single project goes next to it,
  #    multiple projects collapse to their common ancestor.
  if [[ ${#target_dirs[@]} -eq 0 ]]; then
    local -a csproj_files=()
    while IFS= read -r csproj; do
      [[ -n "$csproj" ]] && csproj_files+=("$csproj")
    done < <(find "$install_root" -maxdepth 5 -type f -name "*.csproj" "${find_excludes[@]}" 2>/dev/null)

    if [[ ${#csproj_files[@]} -eq 0 ]]; then
      return  # not a .NET project
    elif [[ ${#csproj_files[@]} -eq 1 ]]; then
      target_dirs=("$(dirname "${csproj_files[0]}")")
    else
      # Common ancestor of all .csproj dirs.
      local common ancestor candidate
      common="$(dirname "${csproj_files[0]}")"
      for f in "${csproj_files[@]:1}"; do
        candidate="$(dirname "$f")"
        # Shrink `common` until it's a prefix of `candidate`.
        while [[ "${candidate#"$common"/}" == "$candidate" && "$candidate" != "$common" ]]; do
          ancestor="$(dirname "$common")"
          [[ "$ancestor" == "$common" ]] && break  # hit filesystem root
          common="$ancestor"
        done
      done
      target_dirs=("$common")
    fi
  fi

  # Deduplicate target dirs.
  local -A seen=()
  local -a unique=()
  for d in "${target_dirs[@]}"; do
    if [[ -z "${seen[$d]:-}" ]]; then
      seen[$d]=1
      unique+=("$d")
    fi
  done

  # 3. Deliver to each target dir.
  for dir in "${unique[@]}"; do
    local target="$dir/.editorconfig"
    local rel="${dir#"$install_root"/}"
    [[ "$rel" == "$dir" ]] && rel="."

    if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
      if [[ -f "$target" ]]; then
        _dry_run_log "would skip $rel/.editorconfig (already present)"
      else
        _dry_run_log "would scaffold $rel/.editorconfig (Octopus baseline for .NET)"
      fi
      continue
    fi

    if [[ -f "$target" ]]; then
      continue  # project already has one — leave intact
    fi

    cp "$template" "$target"
    echo "  → $rel/.editorconfig scaffolded (Octopus baseline for .NET)"
  done
}

# Core files in fixed concatenation order
CORE_FILES=(
  "core/guidelines.md"
  "core/architecture.md"
  "core/commit-conventions.md"
  "core/pr-workflow.md"
  "core/task-management.md"
)

strip_frontmatter() {
  local file="$1"
  # Remove YAML frontmatter (--- to ---) from beginning of file
  awk 'BEGIN{skip=0} /^---$/{skip++; if(skip<=2) next} skip>=2||skip==0{print}' "$file"
}

trim_whitespace() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

normalize_role_color() {
  local raw_color="$1"
  local color
  color="$(trim_whitespace "$raw_color")"

  if [[ "$color" =~ ^[\"\'](.*)[\"\']$ ]]; then
    color="${BASH_REMATCH[1]}"
  fi

  local normalized="${color,,}"

  if [[ "$normalized" =~ ^#[0-9a-f]{6}$ || "$normalized" =~ ^#[0-9a-f]{3}$ ]]; then
    printf '%s' "$normalized"
    return
  fi

  case "$normalized" in
    black)   printf '#000000' ;;
    blue)    printf '#0000ff' ;;
    brown)   printf '#a52a2a' ;;
    cyan)    printf '#00ffff' ;;
    gray|grey) printf '#808080' ;;
    green)   printf '#008000' ;;
    orange)  printf '#ffa500' ;;
    pink)    printf '#ffc0cb' ;;
    purple)  printf '#800080' ;;
    red)     printf '#ff0000' ;;
    teal)    printf '#008080' ;;
    white)   printf '#ffffff' ;;
    yellow)  printf '#ffff00' ;;
    *)       printf '%s' "$color" ;;
  esac
}

normalize_role_frontmatter_for_agent() {
  local agent="$1"

  if [[ "$agent" == "claude" ]]; then
    cat
    return
  fi

  local frontmatter_index=0
  local in_frontmatter=false
  local line=""

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" == "---" ]]; then
      frontmatter_index=$((frontmatter_index + 1))
      if [[ $frontmatter_index -eq 1 ]]; then
        in_frontmatter=true
      elif [[ $frontmatter_index -eq 2 ]]; then
        in_frontmatter=false
      fi
      printf '%s\n' "$line"
      continue
    fi

    if [[ "$in_frontmatter" == "true" ]]; then
      # Strip Claude Code-specific fields not understood by other agents
      [[ "$line" =~ ^tools:[[:space:]] ]] && continue

      if [[ "$agent" == "opencode" && "$line" =~ ^color:[[:space:]]*(.+)$ ]]; then
        printf 'color: "%s"\n' "$(normalize_role_color "${BASH_REMATCH[1]}")"
        continue
      fi
    fi

    printf '%s\n' "$line"
  done
}

deliver_git_hooks() {
  [[ "$OCTOPUS_WORKFLOW" == "true" ]] || return 0

  # Resolve hooks dir (core.hooksPath or .git/hooks), rooted at install root.
  local root
  root="$(_install_root)"
  local hooks_dir
  hooks_dir="$(git -C "$root" rev-parse --git-dir 2>/dev/null)" || return 0
  hooks_dir="$root/$hooks_dir/hooks"
  local core_hooks
  core_hooks="$(git -C "$root" config --local core.hooksPath 2>/dev/null || true)"
  [[ -n "$core_hooks" ]] && hooks_dir="$core_hooks"
  mkdir -p "$hooks_dir"

  # Delegated to cli/lib/hooks.sh so `octopus hooks install` and setup write the
  # same thing (RM-180). What this replaced had three defects that together meant
  # every git-hook fix since RM-029 shipped to nobody: it `cp`-ed the script in
  # INLINE, so the hook froze at the version that installed it; it did nothing at
  # all when the ownership marker was already present, so it never refreshed; and
  # its append branch wrote the delegation line onto the end of the inline copy,
  # after that copy's own `exit 0`, where it could never run.
  local hooks_cmd="$OCTOPUS_DIR/cli/lib/hooks.sh"
  if [[ ! -f "$hooks_cmd" ]]; then
    echo "WARNING: cli/lib/hooks.sh not found — skipping git hooks." >&2
    return 0
  fi

  # RM-029 conditions still gate the audit hook: no audit skill selected, no
  # audit hook. The rules-sync hooks are unconditional (RM-070).
  local skip_args=()
  if [[ "$OCTOPUS_POST_MERGE_AUDIT_HOOK" == "false" ]]; then
    skip_args+=(--skip pre-push)
  else
    local _has_audit=0
    for _skill in "${OCTOPUS_SKILLS[@]}"; do
      case "$_skill" in
        audit-money|audit-tenant|audit-contracts|audit-security|audit-all)
          _has_audit=1; break ;;
      esac
    done
    (( _has_audit )) || skip_args+=(--skip pre-push)
  fi

  ( cd "$root" && HOOKS_RELEASE_ROOT="$OCTOPUS_DIR" \
      bash "$hooks_cmd" install "${skip_args[@]+"${skip_args[@]}"}" ) \
    | sed 's/^/  /'
}

deliver_roles() {
  local agent="$1"
  if [[ ${#OCTOPUS_ROLES[@]} -eq 0 ]]; then return; fi
  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would deliver roles (${OCTOPUS_ROLES[*]}) → ${MANIFEST_DELIVERY_AGENTS_TARGET}"
    return 0
  fi

  # Load base content once (cached across calls)
  if [[ -z "${_ROLES_CONTEXT_LOADED:-}" ]]; then
    _ROLES_BASE_CONTENT=""
    if [[ -f "$OCTOPUS_DIR/roles/_base.md" ]]; then
      _ROLES_BASE_CONTENT=$(cat "$OCTOPUS_DIR/roles/_base.md")
    fi
    _ROLES_CONTEXT_LOADED="true"
  fi

  local output_path="${OCTOPUS_AGENT_OUTPUT[$agent]:-$MANIFEST_OUTPUT}"

  for role in "${OCTOPUS_ROLES[@]}"; do
    local template="$OCTOPUS_DIR/roles/${role}.md"
    if [[ ! -f "$template" ]]; then
      echo "WARNING: Role template '$template' not found. Skipping."
      continue
    fi

    # Build context for this role
    local context_content=""
    if [[ ${#KNOWLEDGE_MODULES[@]} -gt 0 ]]; then
      context_content="$(assemble_knowledge "$role")"
    fi

    local role_content
    role_content=$(awk -v ctx="$context_content" '{
      if ($0 == "{{PROJECT_CONTEXT}}") {
        print ctx
      } else {
        print
      }
    }' "$template" | normalize_role_frontmatter_for_agent "$agent")

    if [[ "$MANIFEST_CAP_AGENTS" == "true" ]]; then
      # Native delivery: individual role files
      local target_dir="$(_install_root)/$MANIFEST_DELIVERY_AGENTS_TARGET"
      mkdir -p "$target_dir"
      echo "$role_content" > "$target_dir/${role}.md"
      if [[ -n "$_ROLES_BASE_CONTENT" ]]; then
        echo "" >> "$target_dir/${role}.md"
        echo "$_ROLES_BASE_CONTENT" >> "$target_dir/${role}.md"
      fi
      echo "  → ${MANIFEST_DELIVERY_AGENTS_TARGET}${role}.md"
    else
      # Inline delivery: append to concatenated output
      local full_output="$(_install_root)/$output_path"
      if [[ ! -f "$full_output" ]]; then continue; fi

      local role_title
      role_title="$(echo "${role:0:1}" | tr '[:lower:]' '[:upper:]')${role:1}"
      echo "" >> "$full_output"
      echo "# Role: $role_title" >> "$full_output"
      echo "" >> "$full_output"
      strip_frontmatter "$template" | awk -v ctx="$context_content" '{
        if ($0 == "{{PROJECT_CONTEXT}}") {
          print ctx
        } else {
          print
        }
      }' >> "$full_output"
      if [[ -n "$_ROLES_BASE_CONTENT" ]]; then
        echo "" >> "$full_output"
        echo "$_ROLES_BASE_CONTENT" >> "$full_output"
      fi
    fi
  done
}

# Track generated workflow command names for collision detection
declare -a GENERATED_WORKFLOW_CMDS=()

# Strip Octopus-internal frontmatter fields (name:, cli:) from a command file
# on delivery — they are source metadata (the CLI dispatches via
# cli/lib/commands.default, not the delivered .md), and only add noise to the
# slash command the agent loads. Keeps description:/agent: and the body intact.
_deliver_cmd_file() {
  awk '
    /^---[[:space:]]*$/ { d++; print; next }
    d==1 && /^(name|cli):/ { next }
    { print }
  ' "$1"
}

# Render a command file as a GitHub Copilot prompt file (RM-156). Copilot prompt
# files (.github/prompts/*.prompt.md) want their own frontmatter, so we drop the
# Octopus source frontmatter entirely and emit description: + mode: agent (workflow
# commands take actions, so `agent` — not `ask` — is correct). The Claude argument
# placeholder `$ARGUMENTS` becomes Copilot's `${input}`.
# Strip a command file's YAML frontmatter (the first two `---` fences) and emit
# the body, replacing the $ARGUMENTS placeholder with the given replacement text.
_strip_frontmatter_body() {
  awk -v repl="$2" '
    /^---[[:space:]]*$/ { d++; if (d <= 2) next }
    d >= 2 { gsub(/\$ARGUMENTS/, repl); print }
  ' "$1"
}

_deliver_prompt_file() {
  local src="$1" desc
  desc=$(grep -m1 '^description:' "$src" | sed 's/^description:[[:space:]]*//')
  printf -- '---\ndescription: %s\nmode: agent\n---\n' "$desc"
  _strip_frontmatter_body "$src" '${input}'
}

# Render a command file as a GitHub Copilot CLI custom agent (RM-159). CLI agents
# (.github/agents/*.agent.md) want minimal, version-robust frontmatter — name +
# description only; model/argument-hint/target vary across CLI releases — and the
# body IS the agent's system prompt. We drop the Octopus source frontmatter, emit
# name: + description:, and translate the slash-command argument placeholder
# `$ARGUMENTS` into prose, since CLI agents have no `${input}` token.
_deliver_cli_agent() {
  local src="$1" name="$2" desc
  desc=$(grep -m1 '^description:' "$src" | sed 's/^description:[[:space:]]*//')
  printf -- '---\nname: %s\ndescription: %s\n---\n' "$name" "$desc"
  _strip_frontmatter_body "$src" 'the request provided by the user'
}

deliver_commands() {
  local agent="$1"
  local output_path="${OCTOPUS_AGENT_OUTPUT[$agent]:-$MANIFEST_OUTPUT}"
  local prefix="${MANIFEST_DELIVERY_COMMANDS_PREFIX:-octopus:}"

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would deliver commands → ${MANIFEST_DELIVERY_COMMANDS_TARGET}"
    return 0
  fi

  if [[ "$MANIFEST_CAP_COMMANDS" == "true" ]]; then
    # Native delivery: individual command files
    local commands_dir="$(_install_root)/$MANIFEST_DELIVERY_COMMANDS_TARGET"
    mkdir -p "$commands_dir"

    # Prune previously-delivered Octopus-owned commands before regenerating, so
    # a command that was renamed or removed between versions (e.g.
    # quality-metrics → code-metrics) doesn't orphan a stale file. Only the
    # prefix-owned set is touched; user-authored, non-prefixed commands stay.
    # (Skills/rules already wipe-and-rebuild their dirs; this is the same
    # guarantee for commands — mirrors the hook prune-by-prefix.)
    if [[ -n "$prefix" ]]; then
      rm -f "$commands_dir/${prefix}"*.md 2>/dev/null || true
    fi

    # Workflow commands
    if [[ "$OCTOPUS_WORKFLOW" == "true" ]]; then
      for cmd_file in "$OCTOPUS_DIR/commands/"*.md; do
        [[ -f "$cmd_file" ]] || continue
        local cmd_name
        cmd_name=$(basename "$cmd_file" .md)
        GENERATED_WORKFLOW_CMDS+=("$cmd_name")
        _deliver_cmd_file "$cmd_file" \
          > "$commands_dir/${prefix}${cmd_name}.md"
        echo "  → ${MANIFEST_DELIVERY_COMMANDS_TARGET}${prefix}${cmd_name}.md"
      done
    fi

    # Custom commands
    if [[ ${#OCTOPUS_CMD_NAMES[@]} -gt 0 ]]; then
      echo "Generating custom slash commands for $agent..."
      for i in "${!OCTOPUS_CMD_NAMES[@]}"; do
        local name="${OCTOPUS_CMD_NAMES[$i]}"

        # Check collision with workflow commands
        local collision=false
        for wf_cmd in "${GENERATED_WORKFLOW_CMDS[@]:-}"; do
          if [[ "$wf_cmd" == "$name" ]]; then
            echo "WARNING: Custom command '$name' conflicts with workflow command. Skipping."
            collision=true
            break
          fi
        done
        [[ "$collision" == true ]] && continue

        local desc="${OCTOPUS_CMD_DESCS[$i]}"
        local run="${OCTOPUS_CMD_RUNS[$i]}"
        cat > "$commands_dir/${prefix}${name}.md" << EOF
---
description: ${desc}
---

Run the following command:

\`\`\`bash
${run}
\`\`\`
EOF
        echo "  → ${MANIFEST_DELIVERY_COMMANDS_TARGET}${prefix}${name}.md"
      done
    fi
  else
    # IDE prompt-file delivery (capability-gated — ADR-011): when the agent declares
    # native_prompt_files, render each workflow command as a Copilot prompt file
    # (.github/prompts/<prefix><name>.prompt.md). Independent of the concatenated
    # output file below — and additive to the CLI text fallback that follows — so it
    # runs first and does not share that file's existence guard.
    if [[ "$MANIFEST_CAP_PROMPT_FILES" == "true" && "$OCTOPUS_WORKFLOW" == "true" ]]; then
      local prompts_dir="$(_install_root)/$MANIFEST_DELIVERY_COMMANDS_TARGET"
      local pf_prefix="${MANIFEST_DELIVERY_COMMANDS_PREFIX:-octopus-}"
      mkdir -p "$prompts_dir"
      # Prune previously-generated prompt files (prefix-owned) before regenerating,
      # mirroring the native-command prune; user-authored prompt files are untouched.
      [[ -n "$pf_prefix" ]] && rm -f "$prompts_dir/${pf_prefix}"*.prompt.md 2>/dev/null || true
      for cmd_file in "$OCTOPUS_DIR/commands/"*.md; do
        [[ -f "$cmd_file" ]] || continue
        local cmd_name
        cmd_name=$(basename "$cmd_file" .md)
        _deliver_prompt_file "$cmd_file" > "$prompts_dir/${pf_prefix}${cmd_name}.prompt.md"
        echo "  → ${MANIFEST_DELIVERY_COMMANDS_TARGET}${pf_prefix}${cmd_name}.prompt.md"
      done
    fi

    # GitHub Copilot CLI custom agents (RM-159): when the agent declares
    # native_cli_agents (capability-gated — ADR-011), a manifest-side allowlist
    # (delivery.commands.cli_agents_select) renders only the SELECTED workflow
    # commands as .github/agents/<prefix><name>.agent.md, invocable from the
    # terminal (copilot --agent=<prefix><name>). Additive to the IDE prompt-files
    # above and selective by design (terminal-driven workflows only). The
    # selection lives in this agent's manifest, not the command source, so other
    # agents' delivery (e.g. Claude) is untouched.
    if [[ "$MANIFEST_CAP_CLI_AGENTS" == "true" && "$OCTOPUS_WORKFLOW" == "true" ]]; then
      local agents_dir="$(_install_root)/$MANIFEST_DELIVERY_CLI_AGENTS_TARGET"
      local ag_prefix="${MANIFEST_DELIVERY_COMMANDS_PREFIX:-octopus-}"
      mkdir -p "$agents_dir"
      # Prune previously-generated agents (prefix-owned) before regenerating;
      # user-authored agent files are untouched.
      [[ -n "$ag_prefix" ]] && rm -f "$agents_dir/${ag_prefix}"*.agent.md 2>/dev/null || true
      # Split the allowlist on commas via read (no pathname expansion, unlike a
      # bare word-split — keeps the loop safe if a name ever contained a glob char).
      local sel; local -a sels
      IFS=',' read -ra sels <<< "$MANIFEST_DELIVERY_CLI_AGENTS_SELECT"
      for sel in "${sels[@]}"; do
        local cmd_file="$OCTOPUS_DIR/commands/${sel}.md"
        [[ -f "$cmd_file" ]] || continue
        _deliver_cli_agent "$cmd_file" "${ag_prefix}${sel}" \
          > "$agents_dir/${ag_prefix}${sel}.agent.md"
        echo "  → ${MANIFEST_DELIVERY_CLI_AGENTS_TARGET}${ag_prefix}${sel}.agent.md"
      done
    fi

    # Inline delivery: workflow commands appended to output
    local full_output="$(_install_root)/$output_path"
    [[ -f "$full_output" ]] || return

    if [[ "$OCTOPUS_WORKFLOW" == "true" ]]; then
      echo "" >> "$full_output"
      echo "# Octopus Commands" >> "$full_output"
      echo "" >> "$full_output"
      echo "When the user invokes any of these commands, follow the instructions and execute the CLI script." >> "$full_output"

      for cmd_file in "$OCTOPUS_DIR/commands/"*.md; do
        [[ -f "$cmd_file" ]] || continue
        local cmd_name cmd_desc
        cmd_name=$(basename "$cmd_file" .md)
        cmd_desc=$(grep '^description:' "$cmd_file" 2>/dev/null | head -1 | sed 's/^description:[[:space:]]*//' || true)

        echo "" >> "$full_output"
        echo "## /octopus:${cmd_name}" >> "$full_output"
        echo "${cmd_desc}" >> "$full_output"
        echo "Run: \`${OCTOPUS_CANONICAL_CLI} ${cmd_name}\`" >> "$full_output"
      done
    fi

    # Custom commands section is already appended by concatenate_from_manifest via append_commands_section
  fi
}

append_commands_section() {
  local output_file="$1"

  if [[ ${#OCTOPUS_CMD_NAMES[@]} -eq 0 ]]; then
    return
  fi

  echo "" >> "$output_file"
  echo "# Custom Project Commands" >> "$output_file"
  echo "" >> "$output_file"
  echo "The following commands are available for common project tasks:" >> "$output_file"
  echo "" >> "$output_file"
  for i in "${!OCTOPUS_CMD_NAMES[@]}"; do
    local name="${OCTOPUS_CMD_NAMES[$i]}"
    local desc="${OCTOPUS_CMD_DESCS[$i]}"
    local run="${OCTOPUS_CMD_RUNS[$i]}"
    echo "- **/octopus:${name}** — ${desc}: \`${run}\`" >> "$output_file"
  done
}

# --- MCP delivery sub-functions ---

_build_mcp_merged() {
  # Build merged MCP JSON from declared servers (returns temp file path)
  local tmp_merged
  tmp_merged=$(mktemp)
  echo '{}' > "$tmp_merged"

  for server in "${OCTOPUS_MCP[@]}"; do
    local server_file="$OCTOPUS_DIR/mcp/${server}.json"
    if [[ ! -f "$server_file" ]]; then
      echo "WARNING: MCP config '$server_file' not found. Skipping."
      continue
    fi
    python3 - "$tmp_merged" "$server_file" << 'PYEOF'
import json, sys
base_path, new_path = sys.argv[1], sys.argv[2]
with open(base_path) as f:
    base = json.load(f)
with open(new_path) as f:
    new = json.load(f)
base.update(new)
with open(base_path, 'w') as f:
    json.dump(base, f)
PYEOF
  done
  echo "$tmp_merged"
}

_inject_mcp_settings_json() {
  local target="$1"
  local merged="$2"
  local settings_file="$(_install_root)/$target"

  if [[ ! -f "$settings_file" ]]; then return; fi

  python3 - "$settings_file" "$merged" << 'PYEOF'
import json, sys
settings_path, mcp_path = sys.argv[1], sys.argv[2]
with open(settings_path) as f:
    settings = json.load(f)
with open(mcp_path) as f:
    mcp = json.load(f)
settings['mcpServers'] = mcp
with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2)
    f.write('\n')
PYEOF
  echo "  → Injected MCP into $target"
}

_inject_mcp_vscode_json() {
  local target="$1"
  local merged="$2"
  local target_path="$(_install_root)/$target"

  mkdir -p "$(dirname "$target_path")"

  python3 - "$merged" "$target_path" << 'PYEOF'
import json, sys

merged_path, output_path = sys.argv[1], sys.argv[2]
with open(merged_path) as f:
    servers = json.load(f)

vscode_servers = {}
for name, config in servers.items():
    if config.get("type") == "http" or "url" in config:
        vscode_servers[name] = {"type": "http", "url": config["url"]}
    elif "command" in config:
        entry = {"type": "stdio", "command": config["command"]}
        if "args" in config:
            entry["args"] = config["args"]
        entry["envFile"] = "${workspaceFolder}/.env.octopus"
        vscode_servers[name] = entry

try:
    with open(output_path) as f:
        existing = json.load(f)
except (FileNotFoundError, json.JSONDecodeError):
    existing = {}

existing["servers"] = vscode_servers
with open(output_path, 'w') as f:
    json.dump(existing, f, indent=2)
    f.write('\n')
PYEOF
  echo "  → Generated $target"
}

_inject_mcp_copilot_cli() {
  local target="$1"
  local merged="$2"

  # Expand ~ to $HOME
  local target_path="${target/#\~/$HOME}"
  mkdir -p "$(dirname "$target_path")"

  python3 - "$merged" "$target_path" << 'PYEOF'
import json, sys

merged_path, output_path = sys.argv[1], sys.argv[2]
with open(merged_path) as f:
    servers = json.load(f)

cli_servers = {}
for name, config in servers.items():
    if config.get("type") == "http" or "url" in config:
        cli_servers[name] = {"type": "http", "url": config["url"]}
    elif "command" in config:
        entry = {"type": "local", "command": config["command"]}
        if "args" in config:
            entry["args"] = config["args"]
        if "env" in config:
            entry["env"] = config["env"]
        cli_servers[name] = entry

try:
    with open(output_path) as f:
        existing = json.load(f)
except (FileNotFoundError, json.JSONDecodeError):
    existing = {}

existing["mcpServers"] = cli_servers
with open(output_path, 'w') as f:
    json.dump(existing, f, indent=2)
    f.write('\n')
PYEOF
  echo "  → Generated $target"
}

_inject_mcp_cli_add() {
  local command_prefix="$1"

  if ! command -v "${command_prefix%% *}" &>/dev/null; then return; fi

  for server in "${OCTOPUS_MCP[@]}"; do
    local server_file="$OCTOPUS_DIR/mcp/${server}.json"
    [[ -f "$server_file" ]] || continue
    # Remove existing server config first (ignore errors)
    $command_prefix remove "$server" 2>/dev/null || true
    if ! python3 - "$server_file" "$server" "$command_prefix" << 'PYEOF'
import json, sys, subprocess, shlex
server_file, server_name, cmd_prefix = sys.argv[1], sys.argv[2], sys.argv[3]
with open(server_file) as f:
    data = json.load(f)
config = data[server_name]
cmd = shlex.split(cmd_prefix) + ["add", server_name]
if config.get("type") == "http" and "url" in config:
    cmd.extend(["--url", config["url"]])
elif "command" in config:
    for k, v in config.get("env", {}).items():
        cmd.extend(["--env", f"{k}={v}"])
    cmd.append("--")
    cmd.append(config["command"])
    cmd.extend(config.get("args", []))
result = subprocess.run(cmd)
sys.exit(result.returncode)
PYEOF
    then
      echo "  WARNING: Failed to inject '$server' via $command_prefix"
    fi
  done
  echo "  → Injected MCP servers via $command_prefix"
}

deliver_mcp() {
  local agent="$1"
  if [[ "$MANIFEST_CAP_MCP" != "true" ]]; then return; fi
  if [[ ${#OCTOPUS_MCP[@]} -eq 0 ]]; then return; fi

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would inject MCP servers (${OCTOPUS_MCP[*]}) → $MANIFEST_DELIVERY_MCP_TARGET"
    return 0
  fi

  echo "Injecting MCP servers for $agent..."

  # Build merged MCP object once per agent
  local tmp_merged
  tmp_merged=$(_build_mcp_merged)

  # Primary delivery method
  local method="$MANIFEST_DELIVERY_MCP_METHOD"
  case "$method" in
    settings_json)  _inject_mcp_settings_json "$MANIFEST_DELIVERY_MCP_TARGET" "$tmp_merged" ;;
    vscode_json)    _inject_mcp_vscode_json "$MANIFEST_DELIVERY_MCP_TARGET" "$tmp_merged" ;;
    copilot_cli)    _inject_mcp_copilot_cli "$MANIFEST_DELIVERY_MCP_TARGET" "$tmp_merged" ;;
    cli_add)        _inject_mcp_cli_add "$MANIFEST_DELIVERY_MCP_COMMAND" ;;
  esac

  # Extra MCP delivery targets
  for i in "${!MANIFEST_MCP_EXTRA_METHODS[@]}"; do
    local extra_method="${MANIFEST_MCP_EXTRA_METHODS[$i]}"
    local extra_target="${MANIFEST_MCP_EXTRA_TARGETS[$i]:-}"
    case "$extra_method" in
      settings_json)  _inject_mcp_settings_json "$extra_target" "$tmp_merged" ;;
      vscode_json)    _inject_mcp_vscode_json "$extra_target" "$tmp_merged" ;;
      copilot_cli)    _inject_mcp_copilot_cli "$extra_target" "$tmp_merged" ;;
      cli_add)        _inject_mcp_cli_add "$extra_target" ;;
    esac
  done

  rm -f "$tmp_merged"
}

manage_env() {
  # In user scope secrets live under XDG config; in repo scope they sit next
  # to the manifest inside the repository (gitignored).
  local env_file
  if _is_user_scope; then
    env_file="$OCTOPUS_USER_CONFIG_DIR/.env.octopus"
    mkdir -p "$OCTOPUS_USER_CONFIG_DIR"
  else
    env_file="$(_install_root)/.env.octopus"
  fi
  local env_example="$OCTOPUS_DIR/.env.octopus.example"

  # Copy template if .env.octopus doesn't exist
  if [[ ! -f "$env_file" ]]; then
    if [[ -f "$env_example" ]]; then
      if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
        _dry_run_log "would create .env.octopus from template"
        return 0
      fi
      cp "$env_example" "$env_file"
      # User-scope secrets must not be world-readable.
      _is_user_scope && chmod 600 "$env_file" 2>/dev/null || true
      ui_success "Created .env.octopus from .env.octopus.example — fill in your values."
    else
      return
    fi
  fi

  # Extract required vars from declared MCP server configs
  local required_vars=()
  for server in "${OCTOPUS_MCP[@]}"; do
    local server_file="$OCTOPUS_DIR/mcp/${server}.json"
    [[ -f "$server_file" ]] || continue
    while IFS= read -r var; do
      required_vars+=("$var")
    done < <(grep -oP '\$\{(\K[^}]+)' "$server_file" | sort -u || true)
  done

  # Check for missing vars
  local missing=()
  for var in "${required_vars[@]}"; do
    if ! grep -q "^${var}=" "$env_file" 2>/dev/null; then
      missing+=("$var")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    ui_warn "Environment variables required by MCP servers but missing from .env.octopus:"
    for var in "${missing[@]}"; do
      ui_detail "- $var"
    done
  fi

  # Check for new vars in .env.octopus.example not in .env.octopus
  if [[ -f "$env_example" ]]; then
    while IFS= read -r var; do
      [[ -z "$var" ]] && continue
      if ! grep -q "^${var}=" "$env_file" 2>/dev/null; then
        ui_info "New variable '$var' found in .env.octopus.example but not in .env.octopus"
      fi
    done < <(grep -oP '^([A-Z_]+)=' "$env_example" | sed 's/=$//' || true)
  fi
}

# Collected gitignore entries from all agents
declare -a ALL_GITIGNORE_ENTRIES=(".env.octopus")

collect_gitignore_entries() {
  local agent="$1"
  local output="${OCTOPUS_AGENT_OUTPUT[$agent]:-$MANIFEST_OUTPUT}"
  [[ -n "$output" ]] && ALL_GITIGNORE_ENTRIES+=("$output")

  for entry in "${MANIFEST_GITIGNORE_EXTRA[@]}"; do
    ALL_GITIGNORE_ENTRIES+=("$entry")
  done
}

update_gitignore() {
  # User scope installs into $HOME; touching ~/.gitignore (if it even exists)
  # would leak Octopus concerns into the user's global git config. Skip.
  if _is_user_scope; then
    return 0
  fi

  local gitignore="$(_install_root)/.gitignore"

  if [[ "${OCTOPUS_DRY_RUN:-}" == "true" ]]; then
    _dry_run_log "would update .gitignore (${ALL_GITIGNORE_ENTRIES[*]})"
    return 0
  fi

  # Create .gitignore if it doesn't exist
  touch "$gitignore"

  # Add octopus marker section if not present
  if ! grep -q "# octopus (auto-generated)" "$gitignore" 2>/dev/null; then
    echo "" >> "$gitignore"
    echo "# octopus (auto-generated)" >> "$gitignore"
  fi

  # Add each entry if not already present
  for entry in "${ALL_GITIGNORE_ENTRIES[@]}"; do
    if ! grep -qF "$entry" "$gitignore" 2>/dev/null; then
      echo "$entry" >> "$gitignore"
    fi
  done
}

validate_cli_deps() {
  if [[ "$OCTOPUS_WORKFLOW" != "true" ]]; then
    return
  fi

  # Check gh
  if ! command -v gh &>/dev/null; then
    ui_warn "'gh' (GitHub CLI) not found. Workflow commands will not work."
    ui_detail "Install: https://cli.github.com/"
    return
  fi

  # Check gh version >= 2.0
  local gh_version
  gh_version=$(gh --version 2>/dev/null | head -1 | grep -oP '\d+\.\d+' | head -1)
  if [[ -n "$gh_version" ]]; then
    local major
    major=$(echo "$gh_version" | cut -d. -f1)
    if [[ "$major" -lt 2 ]]; then
      ui_warn "'gh' version $gh_version found, but >= 2.0 is required for workflow commands."
    fi
  fi

  # Check gh auth
  if ! gh auth status &>/dev/null 2>&1; then
    ui_warn "'gh' is not authenticated. Run 'gh auth login' for workflow commands."
  fi
}

# Allow sourcing without running main
if [[ "${1:-}" == "--source-only" ]]; then
  return 0 2>/dev/null || exit 0
fi

# --- Main execution ---

# User-scope manifest lives in XDG config; repo-scope sits next to the code.
if _is_user_scope; then
  CONFIG_FILE="$OCTOPUS_USER_CONFIG_DIR/.octopus.yml"
else
  CONFIG_FILE="$(_install_root)/.octopus.yml"
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
  ui_error ".octopus.yml not found at $CONFIG_FILE"
  if _is_user_scope; then
    ui_info "Run 'octopus setup --scope=user' to generate it interactively,"
    ui_info "or copy $OCTOPUS_DIR/.octopus.example.yml into $OCTOPUS_USER_CONFIG_DIR/.octopus.yml."
  else
    ui_info "Copy from: octopus/.octopus.example.yml"
  fi
  exit 1
fi


# 1. Parse config
parse_octopus_yml "$CONFIG_FILE"

# 1a. Expand bundles into component arrays (must run before knowledge discovery,
#     rule checks, or delivery). Bundles are additive; explicit lists survive.
expand_bundles

# 1b. Ensure 'common' rule is always first
ensure_common_rule

# 1b'. Apply manifest `exclude:` — subtract members after expansion (RM-144)
_apply_excludes

# 1c. Discover knowledge modules
discover_knowledge

# 1d. Warn about fields that don't make sense in user scope and disable them
# so delivery handlers short-circuit cleanly.
if _is_user_scope; then
  if [[ ${#OCTOPUS_MCP[@]} -gt 0 ]]; then
    ui_warn "Ignoring 'mcp:' in user scope — MCP servers carry secrets and belong in repo-scope manifests."
    OCTOPUS_MCP=()
  fi
  if [[ "$OCTOPUS_WORKFLOW" == "true" ]]; then
    ui_warn "Ignoring 'workflow: true' in user scope — workflow commands only make sense in a repo."
    OCTOPUS_WORKFLOW="false"
  fi
  if [[ ${#OCTOPUS_REVIEWERS[@]} -gt 0 ]]; then
    ui_warn "Ignoring 'reviewers:' in user scope — reviewers are per-repo."
    OCTOPUS_REVIEWERS=()
  fi
  if [[ "$OCTOPUS_GITHUB_ACTION" == "true" ]]; then
    ui_warn "Ignoring 'githubAction: true' in user scope — GitHub Actions live in repo .github/."
    OCTOPUS_GITHUB_ACTION=""
  fi
  if [[ "$OCTOPUS_KNOWLEDGE_ENABLED" == "true" ]]; then
    ui_warn "Ignoring 'knowledge:' in user scope — domain knowledge is per-project."
    OCTOPUS_KNOWLEDGE_ENABLED="false"
    OCTOPUS_KNOWLEDGE_LIST=()
  fi
fi


# 2. Validate CLI dependencies
validate_cli_deps

# 3. Manifest-driven agent generation
# Each agent's delivery chain emits many per-file lines; when OCTOPUS_VERBOSE=0
# (default) we group them under a single "Configuring <agent>" step and surface
# only warnings/errors so the output feels coherent with the setup wizard.
_run_agent_pipeline() {
  local agent="$1"
  load_manifest "$agent"
  generate_main_output "$agent"
  deliver_rules "$agent"
  deliver_skills "$agent"
  deliver_core "$agent"
  deliver_knowledge "$agent"
  deliver_commands "$agent"
  deliver_roles "$agent"
  deliver_mcp "$agent"
  deliver_hooks "$agent"
  deliver_permissions "$agent"
  deliver_effort_level "$agent"
  deliver_boris_settings "$agent"
  deliver_dream_subagent "$agent"
  deliver_github_action "$agent"
  deliver_dotnet_editorconfig "$agent"
  collect_gitignore_entries "$agent"
}

_replay_captured_diagnostics() {
  local log="$1"
  while IFS= read -r line; do
    if [[ "$line" == *ERROR:* ]]; then
      ui_error "${line#*ERROR: }"
    elif [[ "$line" == *WARNING:* ]]; then
      ui_warn "${line#*WARNING: }"
    fi
  done < "$log"
}

_merge_disabled_hooks_cfg

# Opt-out for destructive-action guard (RM-033): append to
# OCTOPUS_DISABLED_HOOKS so the existing filter in deliver_hooks
# removes the hook from the rendered settings.json.
if [[ "$OCTOPUS_DESTRUCTIVE_GUARD" == "false" ]]; then
  if [[ -n "${OCTOPUS_DISABLED_HOOKS:-}" ]]; then
    OCTOPUS_DISABLED_HOOKS="${OCTOPUS_DISABLED_HOOKS},destructive-guard"
  else
    OCTOPUS_DISABLED_HOOKS="destructive-guard"
  fi
  export OCTOPUS_DISABLED_HOOKS
fi

_setup_print_summary() {
  local config_rel="${CONFIG_FILE#"$PROJECT_ROOT/"}"
  [[ "$config_rel" == "$CONFIG_FILE" ]] && config_rel="$CONFIG_FILE"
  ui_success "manifest ready      ($config_rel)"
  [[ ${#OCTOPUS_SKILLS[@]} -gt 0 ]] && ui_success "skills installed    (${OCTOPUS_SKILLS[*]})"
  if [[ "$OCTOPUS_HOOKS" == "true" ]]; then
    local _off="${OCTOPUS_DISABLED_HOOKS:-}"
    if [[ -n "$_off" ]]; then
      ui_success "hooks configured    (off: ${_off//,/, } — 'octopus hooks list')"
    else
      ui_success "hooks configured    (all on — 'octopus hooks list' to review)"
    fi
  fi
  ui_success "permissions written (.claude/settings.json)"
}

for agent in "${OCTOPUS_AGENTS[@]}"; do
  if (( OCTOPUS_VERBOSE )); then
    _run_agent_pipeline "$agent" 2>&1 | sed 's/^/   /'
  else
    _agent_log="$(mktemp)"
    if _run_agent_pipeline "$agent" > "$_agent_log" 2>&1; then
      _replay_captured_diagnostics "$_agent_log"
      rm -f "$_agent_log"
    else
      _rc=$?
      cat "$_agent_log" >&2
      rm -f "$_agent_log"
      exit "$_rc"
    fi
  fi
done

# 3b. Generate knowledge index
generate_knowledge_index

# 3c. Install git hooks (RM-029: pre-push audit-suggest).
deliver_git_hooks

# 4. Manage .env
manage_env

# 5. Update .gitignore
update_gitignore

_setup_print_summary

# User scope touches ~/.claude/settings.json which active Claude Code sessions
# have already loaded. Nudge the user to restart.
if _is_user_scope; then
  ui_info "Restart any active Claude Code / Codex / Gemini sessions for changes to take effect."
fi
