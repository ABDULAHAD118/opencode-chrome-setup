// Group tabs on request.
//   chrome-extension://<id>/group.html?name=Research&color=blue&urls=["https://a.com","https://b.com"]
// or: ...group.html?name=Research&count=4
// Without urls/count it groups every unpinned tab in the current window except itself.

const COLORS = [
  "grey",
  "blue",
  "red",
  "yellow",
  "green",
  "pink",
  "purple",
  "cyan",
  "orange",
];

const status = document.getElementById("status");

function parseUrls(raw) {
  if (!raw) return [];
  try {
    const value = JSON.parse(raw);
    return Array.isArray(value) ? value.filter((v) => typeof v === "string" && v) : [];
  } catch {
    return [];
  }
}

async function run() {
  const params = new URLSearchParams(location.search);
  const name = (params.get("name") || "OpenCode").slice(0, 40);
  const colorRaw = (params.get("color") || "blue").toLowerCase();
  const color = COLORS.includes(colorRaw) ? colorRaw : "blue";
  const urls = parseUrls(params.get("urls"));
  const count = Number.parseInt(params.get("count") || "0", 10) || 0;

  const self = await chrome.tabs.getCurrent();
  if (!self) throw new Error("no current tab");

  const all = await chrome.tabs.query({ windowId: self.windowId });
  const others = all.filter((tab) => tab.id !== self.id);

  let targets;
  if (urls.length) {
    targets = others.filter(
      (tab) => tab.url && urls.some((prefix) => tab.url.startsWith(prefix)),
    );
  } else if (count > 0) {
    targets = others.slice(-count);
  } else {
    targets = others.filter((tab) => !tab.pinned && !tab.url?.startsWith("chrome://"));
  }

  if (!targets.length) {
    status.textContent = "No tabs matched — nothing grouped.";
    setTimeout(() => window.close(), 1600);
    return;
  }

  const groupId = await chrome.tabs.group({ tabIds: targets.map((tab) => tab.id) });
  await chrome.tabGroups.update(groupId, { title: name, color });

  status.textContent = `Grouped ${targets.length} tab(s) into “${name}” (${color}).`;
  if (params.get("stay") !== "1") setTimeout(() => window.close(), 900);
}

run().catch((error) => {
  status.textContent = `Failed: ${error?.message ?? error}`;
  setTimeout(() => window.close(), 2500);
});
