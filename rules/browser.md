# Browser rules

- Use the real Chrome through the `chrome-devtools` MCP server for anything that
  needs a browser: opening links, reading or inspecting pages, clicking,
  filling forms, screenshots, console/network inspection, performance traces,
  and Lighthouse audits.
- Never use the built-in OpenCode in-app browser (`browser` namespace). It is
  disabled by permission config; do not re-enable it for a task.
- Use `webfetch` / `websearch` only when a real browser is unnecessary (plain
  text retrieval or search results).
- Open every new link with `new_page` in its own tab. Keep one tab per task and
  do not navigate or reuse tabs you did not open.
- Pass the explicit `pageId` to page-scoped chrome-devtools calls.
- Leave unrelated tabs alone (mail, dashboards, work apps). Never read, click,
  or navigate a tab that the current task did not open.
- Close the tabs you opened when the task is finished, unless asked to keep them.

## Tab groups

Chrome tab groups come from the "OpenCode Tab Grouper" extension (unpacked, at
`~/.config/opencode/chrome-extension/tab-group`). Chrome derives the id from
that absolute path, so do not assume a literal: read it once per session.

```sh
EXT_ID="$(cat "$HOME/.config/opencode/chrome-extension/tab-group/.extension-id")"
```

On this machine it is `ehngcifpfkbmaibkofbbbgjlhbmbiffc`. After opening a task's
tabs, open one helper tab to group them:

```
chrome-extension://$EXT_ID/group.html?name=<name>&color=<color>&urls=<json-array>
```

- `urls` is a JSON array of URL prefixes; every tab whose URL starts with one is
  grouped. Example: `urls=["https://docs.example.com","https://github.com"]`.
- The helper shows "Grouped N tab(s)" and closes itself. If it says
  "No tabs matched", the prefixes were wrong — fix them, do not group everything.
- Alternative selections: `count=3` (last three tabs) or no selector (all
  unpinned tabs in the window) — use these only when the task owns the window.
- Colors: grey, blue, red, yellow, green, pink, purple, cyan, orange.
- Every tab you open must end up in a group, even if the task opened only one
  tab — never leave an ungrouped tab behind. Create the group before you report
  the work as done.
- Name the group for the task or the site (for example "SEO" for Search Console,
  "Research" for docs), and reuse the same name when returning to that task so
  new tabs join the existing group.
- Never group a tab the task did not open.
- Extension maintenance tools: `list_extensions`, `reload_extension` (after
  editing the extension files), `install_extension` (path to an unpacked
  folder), `uninstall_extension`.

## Visible cursor

The extension injects a blue pointer overlay into every http/https page so the
user can see what the agent is about to touch. Move it before acting:

```js
const el = document.querySelector("<selector>");
const r = el.getBoundingClientRect();
document.dispatchEvent(new CustomEvent("oc-cursor", {
  detail: { x: r.x + r.width / 2, y: r.y + r.height / 2, action: "click" },
}));
```

- Do this before clicking, typing, or selecting: resolve the target with
  `evaluate_script`, move the cursor, then perform the real CDP action on the
  same element. The overlay is cosmetic; it never replaces the real click.
- Pick the **visible** target. `querySelector` can return a hidden duplicate at
  `0,0`; filter candidates to `getBoundingClientRect().width > 0` and, when
  several match, take the largest (or the one in the expected region) before
  moving the cursor.
- Verify the overlay actually exists (`document.getElementById("__oc_cursor")`)
  before relying on it. A tab opened before the extension loaded, or a
  single-page app navigation that never reloaded, will not have the content
  script. If it is missing, inject the same element from `evaluate_script`
  first, then move it. Never assume a dispatched event was heard.
- Never use `innerHTML` for the overlay: Google properties enforce Trusted
  Types and throw. Build the pointer with `createElement` and a CSS `clip-path`.
- Never hide the cursor while the task is running: no `action: "hide"`, no
  timeout, no fade. It stays where the last action landed.
- The overlay lives in the page, so it disappears on navigation and must be
  moved again on the new page.
- It does not exist on `chrome://` or `chrome-extension://` pages, and it is not
  an operating-system cursor: it cannot leave the page or point at browser UI.

## Finishing a task

When the task is complete, close its tab group automatically — do not ask, and
do not leave the tabs open:

```
chrome-extension://$EXT_ID/close.html?name=<group>
```

- Closing every tab in a group removes the group itself.
- Only close groups this task created. Never use `?all=1`, and never close a
  group belonging to other work.
- Confirm the result from the helper page ("Closed N tab(s) in “Name”"), then
  give the answer.
- If the user asked to keep the tabs open, skip this step and say so.

## Updating

The bundle updates itself: a LaunchAgent runs
`~/.config/opencode/bin/update-chrome-setup.sh` at login and daily at 12:00,
which copies any newer published version and asks Chrome to reload the
extension.

- Before the first browser action of a session, check for
  `~/.config/opencode/chrome-extension/tab-group/.needs-reload`. If it exists,
  run `reload_extension` for the id from `.extension-id` above, delete the
  marker, and carry on. An update that ran while Chrome was closed leaves this
  marker; without the reload the old code keeps running.
- Never tell the user to update by copying files or clicking Reload by hand.
  If something looks stale, run
  `~/.config/opencode/bin/update-chrome-setup.sh --check` and report the
  installed and published versions.



