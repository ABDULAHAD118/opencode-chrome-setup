const nameInput = document.getElementById("name");
const colorSelect = document.getElementById("color");
const status = document.getElementById("status");

document.getElementById("go").addEventListener("click", async () => {
  const name = (nameInput.value || "OpenCode").slice(0, 40);
  const color = colorSelect.value;

  const [active] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (!active) {
    status.textContent = "No active tab.";
    return;
  }

  const all = await chrome.tabs.query({ windowId: active.windowId });
  const targets = all.filter(
    (tab) => tab.index > active.index && !tab.pinned && tab.id !== active.id,
  );

  if (!targets.length) {
    status.textContent = "No tabs to the right.";
    return;
  }

  const groupId = await chrome.tabs.group({ tabIds: targets.map((tab) => tab.id) });
  await chrome.tabGroups.update(groupId, { title: name, color });
  status.textContent = `Grouped ${targets.length} tab(s).`;
  setTimeout(() => window.close(), 800);
});
