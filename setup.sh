#!/usr/bin/env bash
# Sets up OpenCode + real Chrome control on a new macOS machine.
# Idempotent: safe to re-run. Backs up opencode.jsonc before changing it.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OC_DIR="$HOME/.config/opencode"
EXT_DIR="$OC_DIR/chrome-extension/tab-group"
RULES_DIR="$OC_DIR/rules"
STATE_DIR="$HOME/.cdp-share"
PORT=9333

say()  { printf '\n\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!\033[0m %s\n' "$1"; }
die()  { printf '\033[1;31mx\033[0m %s\n' "$1" >&2; exit 1; }

say "Checking prerequisites"
command -v node >/dev/null || die "Node.js 20+ is required (https://nodejs.org)."
command -v npx  >/dev/null || die "npx is required (ships with Node.js)."
command -v python3 >/dev/null || die "python3 is required (ships with macOS developer tools)."
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
[ "$NODE_MAJOR" -ge 20 ] || die "Node.js 20 or newer is required; found $(node -v)."
command -v opencode >/dev/null || warn "opencode is not on PATH. Install it first, then re-run."

say "Installing extension, rules and updater into $OC_DIR"
mkdir -p "$EXT_DIR" "$RULES_DIR" "$OC_DIR/bin" "$STATE_DIR"
cp -R "$HERE/extension/." "$EXT_DIR/"
cp "$HERE/rules/browser.md" "$RULES_DIR/browser.md"
chmod 644 "$RULES_DIR/browser.md"
# Hash of the rules as installed, so update.sh can tell a local edit from ours.
shasum -a 256 "$RULES_DIR/browser.md" | cut -d' ' -f1 > "$RULES_DIR/.browser.md.sha256"
install -m 755 "$HERE/update.sh" "$OC_DIR/bin/update-chrome-setup.sh"
# Chrome derives the unpacked id from the absolute path; record it so the rules
# and the updater never guess.
python3 - "$EXT_DIR" > "$EXT_DIR/.extension-id" <<'PY'
import hashlib, sys
digest = hashlib.sha256(sys.argv[1].encode()).hexdigest()[:32]
print("".join(chr(ord("a") + int(c, 16)) for c in digest))
PY
echo "extension -> $EXT_DIR (id $(cat "$EXT_DIR/.extension-id"))"
echo "rules     -> $RULES_DIR/browser.md"
echo "updater   -> $OC_DIR/bin/update-chrome-setup.sh"

say "Installing cdp-share"
npm i -g cdp-share@latest >/dev/null 2>&1 || die "npm install failed."
command -v cdp-share >/dev/null || die "cdp-share was installed but is not on PATH."

say "Starting the relay"
if cdp-share status 2>/dev/null | grep -q '"running": *true'; then
  echo "cdp-share already running on port $PORT"
else
  nohup cdp-share --token auto --log "$STATE_DIR/audit.jsonl" \
    > "$STATE_DIR/start.log" 2>&1 &
  sleep 2
fi

cat <<'BANNER'

  Chrome is about to ask for permission. Do this now:
    1. Open Chrome and go to  chrome://inspect/#remote-debugging
    2. Turn on "Allow remote debugging for this browser instance"
    3. Click "Allow" when the "Allow remote debugging?" dialog appears
       (it is asking on behalf of this setup)

  Waiting up to 120 seconds...

BANNER

ok=0
for _ in $(seq 1 120); do
  if cdp-share status 2>/dev/null | grep -q '"running": *true'; then ok=1; break; fi
  sleep 1
done
[ "$ok" = "1" ] || die "Timed out waiting for approval. Re-run this script after allowing Chrome."

TOKEN="$(python3 -c 'import json,os;print(json.load(open(os.path.expanduser("~/.cdp-share/9333.json")))["token"])')"
[ -n "$TOKEN" ] || die "Could not read the relay token."

say "Writing OpenCode config"
python3 - "$TOKEN" <<'PY'
import json, os, sys, shutil, time

token = sys.argv[1]
home = os.path.expanduser("~")
path = os.path.join(home, ".config", "opencode", "opencode.jsonc")
ext_dir = os.path.join(home, ".config", "opencode", "chrome-extension")
rules = "~/.config/opencode/rules/browser.md"

cfg = {}
if os.path.exists(path) and os.path.getsize(path) > 0:
    backup = path + ".bak-" + time.strftime("%Y%m%d-%H%M%S")
    shutil.copy(path, backup)
    print("backup ->", backup)
    try:
        with open(path) as fh:
            cfg = json.load(fh)
    except Exception:
        print("\n! opencode.jsonc contains comments or is not valid JSON.")
        print("! Merge this block by hand, then re-run:\n")
        print(json.dumps({
            "instructions": [rules],
            "permissions": [{"action": "browser", "resource": "*", "effect": "deny"}],
            "mcp": {"servers": {"chrome-devtools": {
                "type": "local",
                "command": ["npx", "-y", "chrome-devtools-mcp@latest",
                            "--wsEndpoint=ws://127.0.0.1:9333/devtools/browser/cdp-share?token=" + token,
                            "--categoryExtensions",
                            "--filesystem-root=" + ext_dir],
            }}},
        }, indent=2))
        sys.exit(3)

cfg.setdefault("$schema", "https://opencode.ai/config.json")

instructions = cfg.get("instructions") or []
if isinstance(instructions, str):
    instructions = [instructions]
if rules not in instructions:
    instructions.append(rules)
cfg["instructions"] = instructions

perms = cfg.get("permissions") or []
if not any(p.get("action") == "browser" and p.get("effect") == "deny" for p in perms):
    perms.append({"action": "browser", "resource": "*", "effect": "deny"})
cfg["permissions"] = perms

cfg.setdefault("mcp", {}).setdefault("servers", {})["chrome-devtools"] = {
    "type": "local",
    "command": [
        "npx", "-y", "chrome-devtools-mcp@latest",
        "--wsEndpoint=ws://127.0.0.1:9333/devtools/browser/cdp-share?token=" + token,
        "--categoryExtensions",
        "--filesystem-root=" + ext_dir,
    ],
}

with open(path, "w") as fh:
    json.dump(cfg, fh, indent=2)
    fh.write("\n")
print("wrote ->", path)
PY

say "Writing LaunchAgent (starts the relay at login)"
NODE_BIN="$(command -v node)"
CDP_BIN="$(command -v cdp-share)"
CDP_REAL="$(python3 -c 'import os,sys;print(os.path.realpath(sys.argv[1]))' "$CDP_BIN")"
PLIST="$HOME/Library/LaunchAgents/ai.cdp-share.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>ai.cdp-share</string>
  <key>ProgramArguments</key>
  <array>
    <string>$NODE_BIN</string>
    <string>$CDP_REAL</string>
    <string>--token</string><string>$TOKEN</string>
    <string>--log</string><string>$HOME/.cdp-share/audit.jsonl</string>
    <string>--foreground</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>HOME</key><string>$HOME</string>
    <key>PATH</key><string>$(dirname "$NODE_BIN"):/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>StandardOutPath</key><string>$HOME/.cdp-share/daemon.log</string>
  <key>StandardErrorPath</key><string>$HOME/.cdp-share/daemon.err.log</string>
</dict>
</plist>
PLISTEOF
chmod 600 "$PLIST"
echo "plist -> $PLIST (loads at next login)"

say "Writing LaunchAgent (checks for a newer version every day)"
UPDATE_PLIST="$HOME/Library/LaunchAgents/ai.opencode-chrome-update.plist"
cat > "$UPDATE_PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>ai.opencode-chrome-update</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$OC_DIR/bin/update-chrome-setup.sh</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>HOME</key><string>$HOME</string>
    <key>PATH</key><string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key><integer>12</integer>
    <key>Minute</key><integer>0</integer>
  </dict>
  <key>StandardOutPath</key><string>$STATE_DIR/update.log</string>
  <key>StandardErrorPath</key><string>$STATE_DIR/update.err.log</string>
</dict>
</plist>
PLISTEOF
chmod 600 "$UPDATE_PLIST"
UID_NUM="$(id -u)"
launchctl bootout "gui/$UID_NUM/ai.opencode-chrome-update" >/dev/null 2>&1 || true
if launchctl bootstrap "gui/$UID_NUM" "$UPDATE_PLIST" >/dev/null 2>&1; then
  echo "plist -> $UPDATE_PLIST (loaded)"
else
  echo "plist -> $UPDATE_PLIST (loads at next login)"
fi

cat <<EOF

$(printf '\033[1;32m✓\033[0m') Setup complete.

Next:
  1. Restart OpenCode (or run /reload in it).
  2. Open OpenCode and paste agent-prompt.md, or tell it:
       "install the tab-group extension from
        ~/.config/opencode/chrome-extension/tab-group
        and verify with list_extensions"
  3. Test: "open https://example.com and group it"

Relay:   cdp-share status
Logs:    $HOME/.cdp-share/audit.jsonl

Updates install themselves: a LaunchAgent runs
  $OC_DIR/bin/update-chrome-setup.sh
at login and every day at 12:00, and reloads the extension in Chrome when a
newer version is published. Check or force it any time:
  ~/.config/opencode/bin/update-chrome-setup.sh --check
  ~/.config/opencode/bin/update-chrome-setup.sh --force
EOF
