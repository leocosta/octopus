#!/usr/bin/env bash
set -euo pipefail

# Octopus CLI Installer
# Downloads Octopus releases from GitHub and installs the global CLI.
#
# Usage:
#   curl -fsSL https://github.com/leocosta/octopus/releases/latest/download/install.sh | bash
#   # Or with a specific version:
#   curl -fsSL https://github.com/leocosta/octopus/releases/download/v0.15.0/install.sh | bash -s -- --version v0.15.0
#
# This is the source of truth for the release contract. install.ps1 (Windows)
# MUST mirror it — release-asset tarball, SHA-256 + GPG verification, the
# cache-integrity marker, and the shim. When you change the download/verify/shim
# behavior here, update install.ps1 too and run tests/test_install_ps1_invariants.sh.

OCTOPUS_CACHE_DIR="${OCTOPUS_CACHE_DIR:-$HOME/.octopus-cli}"
OCTOPUS_BIN_DIR="${OCTOPUS_BIN_DIR:-$HOME/.local/bin}"
METADATA_FILE="$OCTOPUS_CACHE_DIR/metadata.json"
GITHUB_REPO="leocosta/octopus"
GITHUB_API="https://api.github.com/repos/$GITHUB_REPO"

# Release signing trust anchor. The FULL fingerprint is the out-of-band pin: a
# keyserver cannot serve a different key for the same fingerprint, so fetching
# by fingerprint on a clean machine self-bootstraps the trust root safely. Must
# match OCTOPUS_FPR in templates/github-actions/code-metrics-writer.yml.
OCTOPUS_RELEASE_FPR="${OCTOPUS_GPG_FINGERPRINT:-63C35E66917CE4540CD27592C8BA059A0322F3CD}"
OCTOPUS_GPG_KEYSERVER="${OCTOPUS_GPG_KEYSERVER:-hkps://keys.openpgp.org}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Banner palette
BANNER_BODY='\033[1;38;5;210m'
BANNER_TITLE='\033[1;38;5;210m'

info()    { echo -e "${BLUE}ℹ  $1${NC}"; }
success() { echo -e "${GREEN}✓  $1${NC}"; }
warn()    { echo -e "${YELLOW}⚠  $1${NC}"; }
error()   { echo -e "${RED}✗  $1${NC}" >&2; }

# Parse arguments
VERSION=""
FORCE=false
UNINSTALL=false
NO_SHIM_SETUP=false
PRIOR_VERSION=""  # version recorded in metadata before this run — gates the stale-shim heal

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version|-v)
      VERSION="${2:-}"
      if [[ -z "$VERSION" ]]; then
        error "Missing version argument."
        echo "Usage: install.sh --version v0.15.0" >&2
        exit 1
      fi
      shift 2
      ;;
    --bin-dir)
      OCTOPUS_BIN_DIR="${2:-}"
      if [[ -z "$OCTOPUS_BIN_DIR" ]]; then
        error "Missing --bin-dir argument."
        exit 1
      fi
      shift 2
      ;;
    --cache-root)
      OCTOPUS_CACHE_DIR="${2:-}"
      if [[ -z "$OCTOPUS_CACHE_DIR" ]]; then
        error "Missing --cache-root argument."
        exit 1
      fi
      METADATA_FILE="$OCTOPUS_CACHE_DIR/metadata.json"
      shift 2
      ;;
    --force|-f)
      FORCE=true
      shift
      ;;
    --uninstall)
      UNINSTALL=true
      shift
      ;;
    --no-shim-setup)
      NO_SHIM_SETUP=true
      shift
      ;;
    --help|-h)
      echo "Octopus CLI Installer"
      echo ""
      echo "Usage:"
      echo "  install.sh                    Install latest version"
      echo "  install.sh --version v0.15.0  Install specific version"
      echo "  install.sh --bin-dir <path>   Override default shim directory"
      echo "  install.sh --cache-root <path> Override ~/.octopus-cli cache location"
      echo "  install.sh --force            Reinstall even if already installed"
      echo "  install.sh --uninstall        Remove Octopus CLI"
      echo "  install.sh --no-shim-setup    Skip first-time shim install + PATH setup (used by the CLI). An existing stale shim is still refreshed atomically on a forward-version update — never on a downgrade/backfill."
      echo "  install.sh --help             Show this help"
      echo ""
      echo "Environment:"
      echo "  OCTOPUS_INSTALL_ENDPOINT  Base URL for tarball + checksum + signature (supports file://)"
      echo "  OCTOPUS_GPG_KEYRING       Custom keyring file for signature verification"
      echo "  OCTOPUS_GPG_IMPORT_KEY    ASCII-armored public key to import before verifying"
      echo "  OCTOPUS_REQUIRE_SIGNATURE Set to 1 to refuse installs without a published .asc"
      echo "  OCTOPUS_SKIP_SIGNATURE    Set to 1 to bypass GPG verification (not recommended)"
      exit 0
      ;;
    *)
      error "Unknown argument: $1"
      exit 1
      ;;
  esac
done

# Uninstall mode
if [[ "$UNINSTALL" = true ]]; then
  info "Uninstalling Octopus CLI..."
  rm -f "$OCTOPUS_BIN_DIR/octopus"
  rm -rf "$OCTOPUS_CACHE_DIR"
  success "Octopus CLI removed."
  exit 0
fi

# Check prerequisites
check_prerequisites() {
  local missing=()
  for cmd in curl tar bash; do
    if ! command -v "$cmd" &>/dev/null; then
      missing+=("$cmd")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    error "Missing required commands: ${missing[*]}"
    exit 1
  fi
}

# Fetch the latest release tag from GitHub
get_latest_version() {
  local latest
  local tag='^v?[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.-]+)?$'
  latest="$(curl -fsSL --connect-timeout 10 "$GITHUB_API/releases/latest" 2>/dev/null \
    | sed -nE 's/.*"tag_name"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' | head -1 || true)"
  # The API allows few requests per network. The releases page has no such limit
  # and redirects to the latest one.
  if [[ ! "$latest" =~ $tag ]]; then
    latest="$(curl -fsSLI --connect-timeout 10 -o /dev/null -w '%{url_effective}' \
      "https://github.com/$GITHUB_REPO/releases/latest" 2>/dev/null || true)"
    latest="${latest##*/releases/tag/}"
  fi
  if [[ ! "$latest" =~ $tag ]]; then
    error "Could not find the latest version of Octopus."
    echo "Neither the GitHub API (60 requests an hour for each network) nor the releases page answered." >&2
    echo "Check the connection and try again, or choose a version from https://github.com/$GITHUB_REPO/releases:" >&2
    echo "  bash install.sh --version vX.Y.Z" >&2
    exit 1
  fi
  echo "$latest"
}

# Resolve the base URL for release artifacts.
# When OCTOPUS_INSTALL_ENDPOINT is set, artifacts live at <endpoint>/<version>/
# (supports file:// for tests/offline mirrors). Otherwise use the GitHub archive URL.
resolve_tarball_url() {
  local version="$1"
  if [[ -n "${OCTOPUS_INSTALL_ENDPOINT:-}" ]]; then
    echo "${OCTOPUS_INSTALL_ENDPOINT%/}/$version/octopus-$version.tar.gz"
  else
    # Use the release asset (includes bundled fzf binaries), not the bare git archive.
    echo "https://github.com/$GITHUB_REPO/releases/download/$version/octopus-$version.tar.gz"
  fi
}

resolve_checksum_url() {
  local version="$1"
  if [[ -n "${OCTOPUS_INSTALL_ENDPOINT:-}" ]]; then
    echo "${OCTOPUS_INSTALL_ENDPOINT%/}/$version/octopus-$version.sha256"
  else
    # GitHub release asset (uploaded by the signing pipeline). Without this the
    # default path skipped checksum verification entirely.
    echo "https://github.com/$GITHUB_REPO/releases/download/$version/octopus-$version.sha256"
  fi
}

resolve_signature_url() {
  local version="$1"
  if [[ -n "${OCTOPUS_INSTALL_ENDPOINT:-}" ]]; then
    echo "${OCTOPUS_INSTALL_ENDPOINT%/}/$version/octopus-$version.tar.gz.asc"
  else
    # GitHub release asset. Without this the default `install.sh --version vX`
    # path resolved no signature URL, so GPG verification (and
    # OCTOPUS_REQUIRE_SIGNATURE) were silently inert on GitHub installs.
    echo "https://github.com/$GITHUB_REPO/releases/download/$version/octopus-$version.tar.gz.asc"
  fi
}

# Standard "verification failed" report: the error line, an optional detail
# line, and the remediation hint. Keeps the four failure sites in
# verify_signature consistent.
_signature_failed() {
  local tarball="$1" detail="${2:-}"
  error "GPG signature verification failed for $(basename "$tarball")."
  [[ -n "$detail" ]] && echo "  $detail" >&2
  echo "  Set OCTOPUS_GPG_KEYRING/OCTOPUS_GPG_IMPORT_KEY to a trusted key," >&2
  echo "  or OCTOPUS_SKIP_SIGNATURE=1 to bypass (not recommended)." >&2
}

# Verify the tarball's detached GPG signature.
#
# Default path (no override env): fetch the pinned release key by fingerprint
# from a keyserver if it isn't already present, then require a good signature
# *from that fingerprint*. If the key cannot be obtained (offline / unreachable
# keyserver) the installer warns and continues on SHA-256 only — unless
# OCTOPUS_REQUIRE_SIGNATURE=1, which makes that case fail closed. A signature
# that is present but invalid (tampered tarball, or a good signature from a
# different key) always fails closed.
#
# Honored env vars:
#   OCTOPUS_GPG_FINGERPRINT   — expected signer fingerprint (default: Octopus release key)
#   OCTOPUS_GPG_KEYSERVER     — keyserver to fetch the key from (default: keys.openpgp.org)
#   OCTOPUS_GPG_KEYRING       — verify against this keyring instead of the default user one
#   OCTOPUS_GPG_IMPORT_KEY    — path to an ASCII-armored public key to import first
#   OCTOPUS_REQUIRE_SIGNATURE — set to 1 to fail closed when the key is unobtainable
#   OCTOPUS_SKIP_SIGNATURE    — set to 1 to disable signature verification (not recommended)
verify_signature() {
  local tarball="$1"
  local signature="$2"

  if [[ "${OCTOPUS_SKIP_SIGNATURE:-0}" == "1" ]]; then
    warn "Skipping GPG signature verification (OCTOPUS_SKIP_SIGNATURE=1)."
    return 0
  fi

  if ! command -v gpg &>/dev/null; then
    error "gpg not found — install GnuPG or set OCTOPUS_SKIP_SIGNATURE=1 to bypass."
    return 1
  fi

  # --- Override paths: the caller supplies the trust root explicitly, so any
  # good signature within it passes (unchanged behavior). ---
  if [[ -n "${OCTOPUS_GPG_KEYRING:-}" ]]; then
    if [[ ! -f "$OCTOPUS_GPG_KEYRING" ]]; then
      error "OCTOPUS_GPG_KEYRING=$OCTOPUS_GPG_KEYRING: file not found."
      return 1
    fi
    if ! gpg --verify --batch --no-default-keyring --keyring "$OCTOPUS_GPG_KEYRING" \
         "$signature" "$tarball" >/dev/null 2>&1; then
      _signature_failed "$tarball"
      return 1
    fi
    success "Signature valid."
    return 0
  fi

  if [[ -n "${OCTOPUS_GPG_IMPORT_KEY:-}" && -f "${OCTOPUS_GPG_IMPORT_KEY}" ]]; then
    # Import the supplied key into the default keyring once; idempotent.
    gpg --batch --quiet --import "${OCTOPUS_GPG_IMPORT_KEY}" >/dev/null 2>&1 || true
    if ! gpg --verify --batch --no-auto-key-locate \
         "$signature" "$tarball" >/dev/null 2>&1; then
      _signature_failed "$tarball"
      return 1
    fi
    success "Signature valid."
    return 0
  fi

  # --- Default path: pinned-fingerprint trust anchor. ---
  local fpr="$OCTOPUS_RELEASE_FPR"

  # Self-bootstrap: fetch the release key by its full fingerprint if absent.
  # The fingerprint is the pin — a keyserver cannot return a different key for
  # it — so this is safe to do automatically.
  if ! gpg --list-keys "$fpr" >/dev/null 2>&1; then
    info "Fetching Octopus release key $fpr from $OCTOPUS_GPG_KEYSERVER..."
    gpg --batch --quiet --keyserver "$OCTOPUS_GPG_KEYSERVER" \
        --recv-keys "$fpr" >/dev/null 2>&1 || true
  fi

  # Verify, then classify the outcome from the machine-readable status output in
  # a single pass: the primary-key fingerprint of any good signature (last
  # VALIDSIG field), plus whether gpg reported a bad signature or a missing key.
  local status line validsig_primary="" badsig="" no_pubkey=""
  status="$(gpg --verify --batch --no-auto-key-locate --status-fd 1 \
            "$signature" "$tarball" 2>/dev/null)" || true
  while IFS= read -r line; do
    case "$line" in
      '[GNUPG:] VALIDSIG'*) validsig_primary="${line##* }" ;;
      '[GNUPG:] BADSIG'*)   badsig=1 ;;
      '[GNUPG:] NO_PUBKEY'*) no_pubkey=1 ;;
    esac
  done <<<"$status"

  # A good signature from the pinned primary key — accept. This rejects a
  # foreign key that merely happens to live in the user's keyring.
  if [[ "$validsig_primary" == "$fpr" ]]; then
    success "Signature valid."
    return 0
  fi

  # A signature that is present and verifiably wrong (tampered, or a good
  # signature from a different key) always fails closed.
  if [[ -n "$badsig" || -n "$validsig_primary" ]]; then
    _signature_failed "$tarball" "The signature is not a valid Octopus release signature ($fpr)."
    return 1
  fi

  # The key could not be obtained (offline / unreachable keyserver). Warn and
  # fall back to checksum-only — unless a signature is explicitly required.
  if [[ -n "$no_pubkey" ]]; then
    if [[ "${OCTOPUS_REQUIRE_SIGNATURE:-0}" == "1" ]]; then
      error "Could not obtain the Octopus release key ($fpr) from $OCTOPUS_GPG_KEYSERVER (OCTOPUS_REQUIRE_SIGNATURE=1)."
      return 1
    fi
    warn "Could not obtain the Octopus release key ($fpr) from $OCTOPUS_GPG_KEYSERVER;"
    warn "continuing with checksum-only verification."
    return 0
  fi

  # Anything else (malformed signature, unexpected gpg error) fails closed.
  _signature_failed "$tarball"
  return 1
}

# Exported so write_metadata can embed the verified checksum.
DOWNLOADED_CHECKSUM=""

# Download and extract a release
download_release() {
  local version="$1"
  local dest="$OCTOPUS_CACHE_DIR/cache/$version"

  if [[ -d "$dest" && "$FORCE" != true ]]; then
    # Integrity check: compare the marker written at previous extraction
    # against the freshly-downloaded release checksum. Stale/corrupted
    # cache dirs (e.g. created by aborted downloads or older installers)
    # are purged and re-extracted instead of silently reused.
    local marker="$dest/.cache-sha256"
    local checksum_url
    checksum_url="$(resolve_checksum_url "$version")"
    if [[ -f "$marker" && -n "$checksum_url" ]]; then
      local tmp_sha
      tmp_sha="$(mktemp)"
      if curl -fsSL "$checksum_url" -o "$tmp_sha" 2>/dev/null; then
        local fresh_sha cached_sha
        fresh_sha="$(awk '{print $1}' "$tmp_sha")"
        cached_sha="$(cat "$marker" 2>/dev/null || echo '')"
        rm -f "$tmp_sha"
        if [[ -n "$fresh_sha" && "$fresh_sha" == "$cached_sha" ]]; then
          info "Octopus $version already cached at $dest (integrity OK)"
          DOWNLOADED_CHECKSUM="$cached_sha"
          return 0
        fi
        info "Cache integrity check failed for $version — re-downloading."
      else
        rm -f "$tmp_sha"
        # No checksum endpoint available; trust the cache to avoid breaking
        # offline re-installs. Uses the legacy "dir exists → reuse" path.
        info "Octopus $version already cached at $dest (no checksum endpoint)"
        return 0
      fi
    elif [[ ! -f "$marker" ]]; then
      info "Cache for $version has no integrity marker — re-downloading."
    else
      info "Octopus $version already cached at $dest"
      return 0
    fi
  fi

  info "Downloading Octopus $version..."

  # Create temp directory for extraction
  local tmpdir
  tmpdir="$(mktemp -d)"
  trap "rm -rf '$tmpdir'" EXIT

  # Download tarball (show progress bar)
  local url
  url="$(resolve_tarball_url "$version")"
  if ! curl -fL --progress-bar "$url" -o "$tmpdir/octopus.tar.gz"; then
    error "Failed to download $version from $url."
    echo "Check that the tag exists: https://github.com/$GITHUB_REPO/releases" >&2
    exit 1
  fi

  # Verify SHA256 against the published checksum (GitHub release asset on the
  # default path, or the configured endpoint).
  local checksum_url
  checksum_url="$(resolve_checksum_url "$version")"
  if [[ -n "$checksum_url" ]]; then
    if ! curl -fsSL "$checksum_url" -o "$tmpdir/octopus.sha256"; then
      error "Failed to download checksum from $checksum_url."
      exit 1
    fi
    local expected actual
    expected="$(awk '{print $1}' "$tmpdir/octopus.sha256")"
    actual="$(sha256sum "$tmpdir/octopus.tar.gz" | awk '{print $1}')"
    if [[ "$expected" != "$actual" ]]; then
      error "Checksum mismatch for $version (expected $expected, got $actual)."
      exit 1
    fi
    DOWNLOADED_CHECKSUM="$actual"
  else
    DOWNLOADED_CHECKSUM="$(sha256sum "$tmpdir/octopus.tar.gz" | awk '{print $1}')"
  fi

  # Verify the tarball's detached GPG signature. SHA256 protects against
  # transport corruption; the signature protects against a compromised mirror
  # serving a tampered tarball with a matching checksum file.
  local signature_url
  signature_url="$(resolve_signature_url "$version")"
  if [[ -z "$signature_url" ]]; then
    # No signature URL could be resolved (e.g. a custom endpoint that omits it).
    if [[ "${OCTOPUS_REQUIRE_SIGNATURE:-0}" == "1" ]]; then
      error "OCTOPUS_REQUIRE_SIGNATURE=1 but no signature URL could be resolved."
      exit 1
    fi
  elif curl -fsSL "$signature_url" -o "$tmpdir/octopus.tar.gz.asc" 2>/dev/null; then
    info "Verifying GPG signature..."
    # verify_signature reports its own outcome (valid / checksum-only fallback).
    verify_signature "$tmpdir/octopus.tar.gz" "$tmpdir/octopus.tar.gz.asc" || exit 1
  elif [[ "${OCTOPUS_REQUIRE_SIGNATURE:-0}" == "1" ]]; then
    # 'curl --fail' turned a 404 into a non-zero exit and the signature is required.
    error "No signature published at $signature_url (OCTOPUS_REQUIRE_SIGNATURE=1)."
    exit 1
  fi

  # Extract
  info "Extracting..."
  tar -xzf "$tmpdir/octopus.tar.gz" -C "$tmpdir"

  # The tarball extracts into octopus-<version>/ or octopus-<tag>/
  local extracted_dir
  extracted_dir="$(find "$tmpdir" -maxdepth 1 -type d -name 'octopus-*' | head -1)"
  if [[ -z "$extracted_dir" ]]; then
    error "Unexpected tarball structure."
    exit 1
  fi

  # Move to cache
  mkdir -p "$OCTOPUS_CACHE_DIR/cache"
  rm -rf "$dest" 2>/dev/null || true
  mv "$extracted_dir" "$dest"

  # Write integrity marker so future runs can detect stale caches.
  printf '%s\n' "$DOWNLOADED_CHECKSUM" > "$dest/.cache-sha256"

  success "Octopus $version cached at $dest"
}

# ── Windows `current` junction ────────────────────────────────────────────────
# Kept byte-identical between bin/octopus and install.sh (enforced by
# tests/test_current_junction.sh): install.sh runs standalone, before any
# release tree exists to source.
#
# `current` lives on NTFS when the shell is Git Bash/MSYS, or WSL reaching a
# Windows-side cache through /mnt/<drive>. There `ln -s` is not a link: MSYS
# copies the tree, WSL makes a link Windows cannot follow. Use a junction — the
# link install.ps1 creates — managed through PowerShell.
_current_needs_junction() {
  case "$(uname -s 2>/dev/null)" in MINGW* | MSYS* | CYGWIN*) return 0 ;; esac
  [[ "$1" == /mnt/[a-z]/* ]] && command -v powershell.exe >/dev/null 2>&1
}

_win_path_of() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -w "$1"
  elif command -v wslpath >/dev/null 2>&1; then
    wslpath -w "$1"
  else
    return 1
  fi
}

# Replace <link> with a junction to <target>. The paths reach PowerShell through
# the environment, never through the command text: nothing to quote, so no path
# (or lockfile-supplied version) can close a string and inject code — PowerShell
# also ends '…' on U+2018–U+201B, which escaping ASCII ' alone does not cover.
# WSLENV forwards them when the caller is WSL. An existing link is removed with
# Directory.Delete($l), which drops the link, never the tree behind it; a REAL
# directory there is a copy an older `ln -s` left, removed with
# Directory.Delete($l, $true), which unlinks nested reparse points instead of
# following them (Remove-Item -Recurse follows them on Windows PowerShell 5.1).
_relink_junction() {
  local wl wt
  wl="$(_win_path_of "$1")" && wt="$(_win_path_of "$2")" || return 1
  OCTOPUS_JUNCTION_LINK="$wl" OCTOPUS_JUNCTION_TARGET="$wt" \
    WSLENV="${WSLENV:+$WSLENV:}OCTOPUS_JUNCTION_LINK:OCTOPUS_JUNCTION_TARGET" \
    MSYS2_ARG_CONV_EXCL='*' powershell.exe -NoProfile -NonInteractive -Command '
$ErrorActionPreference = "Stop"
$l = $env:OCTOPUS_JUNCTION_LINK; $t = $env:OCTOPUS_JUNCTION_TARGET
$i = Get-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue
if ($i) { if ($i.LinkType) { [IO.Directory]::Delete($l) } else { [IO.Directory]::Delete($l, $true) } }
New-Item -ItemType Junction -Path $l -Target $t | Out-Null' >/dev/null
}

# Update the "current" symlink (a junction on Windows — see above).
update_symlink() {
  local version="$1"
  local target="$OCTOPUS_CACHE_DIR/cache/$version"
  local link="$OCTOPUS_CACHE_DIR/current"

  if _current_needs_junction "$link"; then
    _relink_junction "$link" "$target" ||
      warn "could not point $link at $target — hooks and shims may resolve an older release."
    return 0
  fi
  rm -f "$link"
  ln -sf "$target" "$link"
}

# Write metadata.json so the shim can resolve the version without git
write_metadata() {
  local version="$1"
  local timestamp
  timestamp="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  mkdir -p "$(dirname "$METADATA_FILE")"
  cat > "$METADATA_FILE" <<EOF
{
  "version": "$version",
  "checksum": "$DOWNLOADED_CHECKSUM",
  "installed_at": "$timestamp",
  "release_path": "$OCTOPUS_CACHE_DIR/cache/$version"
}
EOF
}

# Install the shim — copies bin/octopus from the extracted release tree.
# Previously this function embedded the shim via a HEREDOC, duplicating
# ~240 lines of bin/octopus and creating a drift risk. See RM-019.
install_shim() {
  local version="$1"
  local source_shim="$OCTOPUS_CACHE_DIR/cache/$version/bin/octopus"

  if [[ ! -f "$source_shim" ]]; then
    error "Shim not found in extracted release at $source_shim"
    exit 1
  fi

  mkdir -p "$OCTOPUS_BIN_DIR"
  cp "$source_shim" "$OCTOPUS_BIN_DIR/octopus"
  chmod +x "$OCTOPUS_BIN_DIR/octopus"
  success "Installed shim to $OCTOPUS_BIN_DIR/octopus"
}

# Version recorded in metadata.json before this run overwrites it.
read_installed_version() {
  [[ -f "$METADATA_FILE" ]] || return 0
  grep -o '"version"[[:space:]]*:[[:space:]]*"[^"]*"' "$METADATA_FILE" 2>/dev/null \
    | head -n1 | sed -E 's/.*"([^"]*)"$/\1/'
}

# True when $1 (the version being installed) is the same as or newer than $2.
# An empty prior (fresh install) counts as forward. Uses `sort -V` for semver.
version_is_forward() {
  local new="$1" prior="$2"
  [[ -z "$prior" || "$new" == "$prior" ]] && return 0
  [[ "$(printf '%s\n%s\n' "$new" "$prior" | sort -V | tail -n1)" == "$new" ]]
}

# Heal a stale shim left behind by an older CLI. `octopus update` invokes this
# installer with --no-shim-setup, so a shim that predates self-update (sync_shim
# in bin/octopus) would never refresh via `update` — only via a full reinstall.
# Since the CLI re-fetches this installer fresh from main on every update, this
# branch closes that gap with no manual copy. Guards keep it conservative:
# refresh only an EXISTING shim (never create a stray one), only on a forward
# version move (a pinned-old backfill must not downgrade the global shim), and
# only via an atomic rename — the running shim may be the file we replace.
heal_stale_shim() {
  local version="$1"
  local source="$OCTOPUS_CACHE_DIR/cache/$version/bin/octopus"
  local dest="$OCTOPUS_BIN_DIR/octopus"

  [[ -f "$source" && -f "$dest" ]] || return 0
  cmp -s "$dest" "$source" && return 0                 # already current
  version_is_forward "$version" "$PRIOR_VERSION" || return 0
  [[ -w "$OCTOPUS_BIN_DIR" ]] || return 0

  local tmp
  tmp="$(mktemp "$OCTOPUS_BIN_DIR/.octopus-shim.XXXXXX")" || return 0
  if cp "$source" "$tmp" && chmod +x "$tmp" && mv -f "$tmp" "$dest"; then
    success "Refreshed stale shim at $dest"
  else
    rm -f "$tmp"
    warn "Could not refresh shim at $dest — reinstall manually."
  fi
}

# Check if bin dir is in PATH
check_path() {
  if [[ ":$PATH:" != *":$OCTOPUS_BIN_DIR:"* ]]; then
    warn "$OCTOPUS_BIN_DIR is not in your PATH."
    echo ""
    echo "Add it to your shell profile:"
    echo "  echo 'export PATH=\"$OCTOPUS_BIN_DIR:\$PATH\"' >> ~/.bashrc  # or ~/.zshrc"
    echo "  source ~/.bashrc"
    echo ""
  fi
}

# Main installation flow
main() {
  printf '%b\n' \
    "" \
    "  🐙  ${BANNER_TITLE}OCTOPUS${NC}  CLI Installer" \
    ""

  check_prerequisites

  # Capture the currently-installed version before write_metadata overwrites it,
  # so heal_stale_shim can tell a forward update from a pinned-old backfill.
  PRIOR_VERSION="$(read_installed_version || true)"

  # Determine version
  if [[ -z "$VERSION" ]]; then
    info "No version specified, fetching latest..."
    VERSION="$(get_latest_version)"
  fi

  success "Installing Octopus $VERSION"

  # Download
  download_release "$VERSION"

  # Symlink and metadata
  update_symlink "$VERSION"
  write_metadata "$VERSION"

  # Install shim (copied from the downloaded release tree — see RM-019).
  # Under --no-shim-setup (CLI-driven update/backfill) we skip first-time install
  # and PATH setup, but still heal an existing stale shim on a forward update so
  # `octopus update` propagates shim changes without a manual reinstall.
  if [[ "$NO_SHIM_SETUP" != true ]]; then
    install_shim "$VERSION"
    check_path
  else
    heal_stale_shim "$VERSION"
  fi

  echo ""
  echo -e "${GREEN}  ✓  Octopus CLI ${VERSION} installed!${NC}"
  echo ""
  echo "  Get started:"
  echo -e "    ${BLUE}octopus setup${NC}     Configure Octopus in the current repository"
  echo -e "    ${BLUE}octopus doctor${NC}    Verify installation health"
  echo -e "    ${BLUE}octopus --help${NC}    Show all available commands"
  echo ""
  echo "  Workflow commands (inside a configured repo):"
  echo "    octopus dev-flow          Guided development workflow"
  echo "    octopus pr-open           Open a pull request"
  echo "    octopus release           Create a versioned release"
  echo ""
  echo "  Docs: https://github.com/leocosta/octopus"
  echo ""
  echo "  Uninstall:"
  echo "    curl -fsSL https://github.com/leocosta/octopus/releases/latest/download/install.sh | bash -s -- --uninstall"
  echo ""
}

main "$@"
