# Prompt to paste into OpenCode on the new machine

Copy everything below into OpenCode after running `./setup.sh` and restarting it.

---

Finish the Chrome setup on this machine. Do these steps in order and report what
each one returns:

1. Call `install_extension` with
   path `/Users/REPLACE_ME/.config/opencode/chrome-extension/tab-group`, then
   `list_extensions` and confirm `OpenCode Tab Grouper` is enabled.
2. Call `list_pages` to prove the MCP is attached to the real Chrome.
3. Open `https://example.com` in a new tab, move the cursor overlay to the page
   heading by dispatching an `oc-cursor` CustomEvent, and confirm
   `document.getElementById("__oc_cursor")` exists with opacity 1.
4. Group that tab under the name "Setup" with color blue, then close the tab.
5. Report: extension version, current Chrome tabs (names only), and whether the
   cursor overlay verified.

Do not change any other configuration. If `install_extension` fails with an
"outside workspace roots" error, tell me the exact message instead of editing
the config.

---

Replace `/Users/REPLACE_ME` with your home directory if it differs.
