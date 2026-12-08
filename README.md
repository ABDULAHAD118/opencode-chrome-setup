# OpenCode + real Chrome setup

Portable bundle for reproducing this setup on another macOS machine:

- OpenCode drives **your real Chrome** (not a separate profile, not the built-in browser).
- Every opened tab lands in a **named, colored Chrome tab group**.
- A visible **blue agent cursor** moves to each target before the click.
- Chrome asks for debugging permission **once**, not on every reconnect.

## Prerequisites

| Requirement | Notes |
|---|---|
| macOS | Tested on Intel/Apple silicon |
| Chrome 144+ | Older Chrome has no `chrome://inspect` remote debugging toggle |
| Node.js 20+ | Ships `npx`; check with `node -v` |
| OpenCode | `opencode` must be on PATH |
| python3 | Ships with macOS developer tools |

## Steps

```sh
# 1. copy this folder to the new laptop, then:
cd opencode-chrome-setup
chmod +x setup.sh
./setup.sh
```

The script will pause and tell you to enable remote debugging. Do it then:

1. Open Chrome → `chrome://inspect/#remote-debugging`
2. Tick **Allow remote debugging for this browser instance**
3. Click **Allow** on the permission dialog

```sh
# 2. restart OpenCode, then paste the contents of agent-prompt.md
```

That's it. The agent finishes the extension install and verifies everything.

## What the script installs

| Path | Purpose |
|---|---|
| `~/.config/opencode/chrome-extension/tab-group/` | Extension: tab grouping + cursor overlay |
| `~/.config/opencode/rules/browser.md` | Agent rules: real Chrome only, group every tab, move cursor first |
| `~/.config/opencode/opencode.jsonc` | MCP server, `browser` deny rule, instructions entry (backed up first) |
| `~/.cdp-share/` | Relay state, token, audit log |
| `~/Library/LaunchAgents/ai.cdp-share.plist` | Starts the relay at login |
| global npm: `cdp-share` | Holds the single approved Chrome connection |

## How the pieces fit

```
OpenCode → chrome-devtools MCP ──ws──> cdp-share (127.0.0.1:9333, token)
                                            │  one approved socket
                                            ▼
                                        your Chrome
```

Without the relay, every MCP restart triggers Chrome's "Allow remote debugging?"
dialog, because Chrome grants permission per WebSocket. The relay holds one
approved socket and multiplexes clients through it.

The extension is separate: Chrome's DevTools protocol cannot create tab groups or
draw a cursor, so those come from `chrome.tabs.group` / `chrome.tabGroups` and a
DOM overlay injected into each page.

## Manual extension install (only if the agent path fails)

1. `chrome://extensions`
2. Enable **Developer mode**
3. **Load unpacked** → select `~/.config/opencode/chrome-extension/tab-group`
4. Note the ID; the agent needs it only if you ask it to reload/uninstall

## Updating an existing machine

```sh
cd opencode-chrome-setup
git pull
./setup.sh
```

The script re-copies the extension and rules and leaves the running relay alone.
Then reload the extension so Chrome picks up the new code — ask the agent for
`reload_extension`, or click **Reload** on the card in `chrome://extensions`.

**1.3.0** — the cursor no longer fades out mid-task and re-attaches if the page
drops it; finished tasks close their own tab group via `close.html`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Could not connect to Chrome` | `cdp-share status`; if not running, `cdp-share --token <token> --log ~/.cdp-share/audit.jsonl` |
| Prompt appears every reconnect | The MCP is talking to Chrome directly — check `--wsEndpoint` is in the config, and that the relay is running |
| Prompt after reboot | Expected once: a new Chrome process is a new trust boundary |
| No cursor on a page | Content script only runs on page load; agent must inject the overlay for pages opened before install, or SPA navigations without reload |
| Cursor never appears on Google sites | `innerHTML` is blocked by Trusted Types — the overlay must be built with `createElement` + `clip-path` |
| Cursor disappears mid-task | Fixed in extension 1.3.0: the pointer no longer fades and re-attaches itself. Reload the extension (`reload_extension`) after updating |
| Tabs left open after a task | Agent must call `close.html?name=<group>` when done; closing all tabs in a group removes the group |
| Extension gone after restart | Chrome's "Disable developer mode extensions" bubble → **Keep** |
| `EADDRINUSE` in daemon log | Another relay instance already owns the port; normal after a login-time start |
| Token mismatch | Re-read `~/.cdp-share/9333.json` and update the `--wsEndpoint` argument |

## Security notes

- The relay listens on **127.0.0.1 only** and requires a token.
- The token is stored in plain text in `~/.cdp-share/9333.json` and the plist.
  Any process running as you can read it.
- Remote debugging grants full control of the browser, including every signed-in
  site. Disable the `chrome://inspect` toggle when you are done with it.
- `~/.cdp-share/audit.jsonl` records connects, disconnects and commands (no typed
  text or passwords; URLs are recorded).
