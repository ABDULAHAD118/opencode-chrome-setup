#!/usr/bin/env bash
# Self-updater for the OpenCode + Chrome bundle.
#
#   ./update.sh            install a newer published version, if there is one
#   ./update.sh --force    reinstall the latest published version regardless
#   ./update.sh --check    print state only, change nothing
#
# Runs daily from a LaunchAgent, so an installed machine keeps itself current
# without copying files by hand. Exit codes: 0 current, 10 updated, 1 failure.
set -euo pipefail

REPO="ABDULAHAD118/opencode-chrome-setup"
BRANCH="main"
BASE="$HOME/.config/opencode"
EXT="$BASE/chrome-extension/tab-group"
RULES="$BASE/rules/browser.md"
HASH_FILE="$BASE/rules/.browser.md.sha256"
MARKER="$EXT/.needs-reload"

# Chrome derives an unpacked extension's id from its absolute path: the first
# 32 hex digits of sha256(path), each 0-f mapped to a-p. A different home
# directory therefore means a different id, so never hardcode it.
ext_id() {
  if [ -s "$EXT/.extension-id" ]; then
    cat "$EXT/.extension-id"
    return
  fi
  python3 - "$EXT" <<'PY'
import hashlib, sys
path = sys.argv[1]
digest = hashlib.sha256(path.encode()).hexdigest()[:32]
print("".join(chr(ord("a") + int(c, 16)) for c in digest))
PY
}

MODE="update"
case "${1:-}" in
  --force) MODE="force" ;;
  --check) MODE="check" ;;
  "") ;;
  *) echo "unknown option: $1" >&2; exit 1 ;;
esac

command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }

version_of() {
  python3 - "$1" <<'PY'
import json, sys
try:
    print(json.load(open(sys.argv[1]))["version"])
except Exception:
    print("0.0.0")
PY
}

newer() {
  python3 - "$1" "$2" <<'PY'
import sys

def parts(v):
    out = []
    for chunk in v.split("."):
        digits = "".join(c for c in chunk if c.isdigit())
        out.append(int(digits) if digits else 0)
    return tuple(out)

a, b = parts(sys.argv[1]), parts(sys.argv[2])
width = max(len(a), len(b))
a += (0,) * (width - len(a))
b += (0,) * (width - len(b))
print("yes" if a > b else "no")
PY
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CUR="$(version_of "$EXT/manifest.json")"

# Fetch the published tree. OCS_TARBALL overrides the download (used by tests).
if [ -n "${OCS_TARBALL:-}" ]; then
  cp "$OCS_TARBALL" "$TMP/src.tgz"
elif command -v curl >/dev/null && \
     curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" -o "$TMP/src.tgz"; then
  :
else
  echo "could not reach GitHub; keeping version $CUR" >&2
  exit 1
fi

tar -xzf "$TMP/src.tgz" -C "$TMP"
SRC="$(find "$TMP" -maxdepth 1 -type d -name 'opencode-chrome-setup-*' | head -1)"
[ -n "$SRC" ] || { echo "unexpected archive layout" >&2; exit 1; }
[ -f "$SRC/extension/manifest.json" ] || { echo "archive has no extension" >&2; exit 1; }

NEW="$(version_of "$SRC/extension/manifest.json")"

if [ "$MODE" = "check" ]; then
  echo "installed=$CUR published=$NEW"
  [ "$(newer "$NEW" "$CUR")" = "yes" ] && exit 10
  exit 0
fi

if [ "$MODE" != "force" ] && [ "$(newer "$NEW" "$CUR")" != "yes" ]; then
  echo "UP TO DATE $CUR"
  exit 0
fi

install -d "$EXT" "$(dirname "$RULES")"
cp -R "$SRC/extension/." "$EXT/"
rm -f "$MARKER"

# Rules: only overwrite when the user has not edited them since the last install.
if [ -f "$RULES" ] && [ -f "$HASH_FILE" ] && \
   [ "$(shasum -a 256 "$RULES" | cut -d' ' -f1)" != "$(cat "$HASH_FILE")" ]; then
  if [ "$(shasum -a 256 "$RULES" | cut -d' ' -f1)" = \
       "$(shasum -a 256 "$SRC/rules/browser.md" | cut -d' ' -f1)" ]; then
    # something rewrote it with the published text; resync the marker
    shasum -a 256 "$RULES" | cut -d' ' -f1 > "$HASH_FILE"
  else
    cp "$SRC/rules/browser.md" "$RULES.new"
    echo "rules edited locally: wrote $RULES.new for a manual merge" >&2
  fi
else
  cp "$SRC/rules/browser.md" "$RULES"
  shasum -a 256 "$RULES" | cut -d' ' -f1 > "$HASH_FILE"
fi

# The extension is code inside Chrome; copied files only apply after a reload.
EXT_ID="$(ext_id)"
echo "UPDATED $CUR -> $NEW"

if [ "${OCS_NO_RELOAD:-}" = "1" ]; then
  printf '%s\n' "$NEW" > "$MARKER"
  echo "reload skipped (OCS_NO_RELOAD=1)"
elif pgrep -x "Google Chrome" >/dev/null 2>&1 && \
     open -a "Google Chrome" "chrome-extension://$EXT_ID/reload.html?auto=1" 2>/dev/null; then
  echo "reload requested in Chrome"
else
  printf '%s\n' "$NEW" > "$MARKER"
  echo "Chrome is not running: reload pending (the agent reloads on next use)"
fi

exit 10
