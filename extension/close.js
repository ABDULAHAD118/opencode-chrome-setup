// Close a finished task's tab group.
//   chrome-extension://<id>/close.html?name=Research
//   ...?name=Research&stay=1     (keep this helper tab open)
//   ...?all=1                    (every group, when name is omitted)
// Closing every tab in a group removes the group itself.

const statusEl = document.getElementById("status");

async function run() {
  const params = new URLSearchParams(location.search);
  const name = (params.get("name") || "").trim();
  const stay = params.get("stay") === "1";

  const groups = name
    ? await chrome.tabGroups.query({ title: name })
    : params.get("all") === "1"
      ? await chrome.tabGroups.query({})
      : [];

  if (!groups.length) {
    statusEl.textContent = name
      ? `No tab group named “${name}”.`
      : "Pass ?name=<group> or ?all=1.";
    setTimeout(() => window.close(), 1800);
    return;
  }

  let closedTabs = 0;
  const closedGroups = [];

  for (const group of groups) {
    const tabs = await chrome.tabs.query({ groupId: group.id });
    if (!tabs.length) continue;
    await chrome.tabs.remove(tabs.map((tab) => tab.id));
    closedTabs += tabs.length;
    closedGroups.push(group.title || `(untitled ${group.id})`);
  }

  statusEl.textContent = `Closed ${closedTabs} tab(s) in ${closedGroups
    .map((title) => `“${title}”`)
    .join(", ")}.`;

  if (!stay) setTimeout(() => window.close(), 900);
}

run().catch((error) => {
  statusEl.textContent = `Failed: ${error?.message ?? error}`;
  setTimeout(() => window.close(), 2500);
});
