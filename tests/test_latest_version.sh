#!/usr/bin/env bash
# tests/test_latest_version.sh — finding the latest release when GitHub's API does
# not answer (it allows 60 requests an hour per network). No network is used.
set -uo pipefail

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# An installed shim: a release in the cache, and no git checkout around it.
mkdir -p "$WORK/bin" "$WORK/fake" "$WORK/home/.octopus-cli/cache/v1.0.0/cli" "$WORK/project"
cp "$OCTOPUS_DIR/bin/octopus" "$WORK/bin/octopus"
touch "$WORK/home/.octopus-cli/cache/v1.0.0/cli/octopus.sh"
ln -s "$WORK/home/.octopus-cli/cache/v1.0.0" "$WORK/home/.octopus-cli/current"

# curl: what the API and the releases page answer; every download is refused.
cat > "$WORK/fake/curl" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$CURL_LOG"
case "$*" in
  *api.github.com*|*mirror.test*) [[ -n "${API:-}" ]] && { echo "$API"; exit 0; }; exit 22 ;;
  *releases/latest*) [[ -n "${PAGE:-}" ]] && { printf '%s' "$PAGE"; exit 0; }; exit 6 ;;
esac
exit 22
SH
chmod +x "$WORK/fake/curl"
export CURL_LOG="$WORK/curl.log"
PAGE_OK="https://github.com/leocosta/octopus/releases/tag/v1.9.0"

shim() { : > "$CURL_LOG"; OUT="$(cd "$WORK/project" && HOME="$WORK/home" PATH="$WORK/fake:$PATH" bash "$WORK/bin/octopus" "$@" 2>&1)"; RC=$?; }
installer() { : > "$CURL_LOG"; OUT="$(HOME="$WORK/home2" PATH="$WORK/fake:$PATH" bash "$OCTOPUS_DIR/install.sh" --bin-dir "$WORK/bin2" 2>&1)"; RC=$?; }

for cmd in install update; do
  API='{"tag_name": "v1.8.0"}' PAGE="$PAGE_OK" shim $cmd
  check "$cmd: the API answers, and is believed"        contains "Octopus v1.8.0..." "$OUT"
  PAGE="$PAGE_OK" shim $cmd
  check "$cmd: without the API, the releases page tells" contains "Octopus v1.9.0..." "$OUT"
  shim $cmd
  check "$cmd: without either, it stops"                test "$RC" -ne 0
  check "$cmd: before trying to install"                lacks_text "could not install" "$OUT"
  check "$cmd: says that the version was not found"     contains "latest version" "$OUT"
  check "$cmd: why"                                     contains "60 requests an hour" "$OUT"
  check "$cmd: and what to do"                          contains "octopus $cmd --version" "$OUT"
  PAGE="https://example.test/tag/../../x" shim $cmd
  check "$cmd: an odd answer is not used as a version"  contains "latest version" "$OUT"
  API='{"message": "API rate limit exceeded"}' shim $cmd
  check "$cmd: nor is an error of the API"              contains "latest version" "$OUT"
  OCTOPUS_API_ENDPOINT="https://mirror.test/latest" PAGE="$PAGE_OK" shim $cmd
  check "$cmd: a mirror that fails is not replaced by GitHub" lacks_text "v1.9.0" "$OUT"
  check "$cmd: and is named"                            contains "mirror.test" "$OUT"
done
shim update --latest
check "update --latest explains too"                    contains "60 requests an hour" "$OUT"

API='{"tag_name": "v1.8.0"}' installer
check "install.sh: the API answers, and is believed"    contains "v1.8.0" "$(cat "$CURL_LOG")"
PAGE="$PAGE_OK" installer
check "install.sh: without the API, the releases page tells" contains "download/v1.9.0/" "$(cat "$CURL_LOG")"
installer
check "install.sh: without either, it stops and says why" contains "60 requests an hour" "$OUT"
check "install.sh: and what to do"                      contains "--version v" "$OUT"

# A source checkout can install itself without a network, and says that it does.
git -C "$WORK" init -q src && mkdir -p "$WORK/src/bin" "$WORK/src/cli" && cp "$OCTOPUS_DIR/bin/octopus" "$WORK/src/bin/"
touch "$WORK/src/cli/octopus.sh"
git -C "$WORK/src" add -A && git -C "$WORK/src" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -qm x && git -C "$WORK/src" -c tag.gpgsign=false tag v1.5.0
OUT="$(cd "$WORK/project" && HOME="$WORK/home3" PATH="$WORK/fake:$PATH" bash "$WORK/src/bin/octopus" install 2>&1)"
check "a checkout falls back to its own tag"            contains "Installed Octopus v1.5.0" "$OUT"
check "and says so"                                     contains "this checkout" "$OUT"

summary "latest-version"
