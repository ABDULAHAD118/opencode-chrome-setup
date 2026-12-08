// Ask Chrome to reload this unpacked extension so new files take effect.
//   chrome-extension://<id>/reload.html?auto=1
//
// Only reloads when ?auto=1 is present, so opening the page by hand without the
// parameter is harmless. Chrome closes the extension's own pages during the
// reload, so this tab disappears by itself.

const statusEl = document.getElementById("status");

if (new URLSearchParams(location.search).get("auto") === "1") {
  statusEl.textContent = "Reloading…";
  setTimeout(() => chrome.runtime.reload(), 250);
} else {
  statusEl.textContent = "Pass ?auto=1 to reload the extension.";
}
