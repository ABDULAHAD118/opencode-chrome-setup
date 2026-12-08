// Visible agent cursor: a fake pointer rendered into the page, animated to
// whatever the agent is about to touch. It stays visible until the page is
// replaced; it never fades on a timer, and it re-attaches itself if the page
// removes it.
//
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { x, y } }));
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { x, y, action: "click" } }));
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { action: "hide" } }));
(() => {
  if (window.__ocCursorInstalled) return;
  window.__ocCursorInstalled = true;

  const ID = "__oc_cursor";
  let lastX = null;
  let lastY = null;

  // No innerHTML: pages with Trusted Types (Google properties) throw on it.
  function ensurePointer() {
    let el = document.getElementById(ID);
    if (el && el.isConnected) return el;
    el = document.createElement("div");
    el.id = ID;
    el.setAttribute("aria-hidden", "true");
    el.style.cssText = [
      "position:fixed",
      "left:0",
      "top:0",
      "width:22px",
      "height:22px",
      "z-index:2147483647",
      "pointer-events:none",
      "opacity:0",
      "background:#1a73e8",
      "clip-path:polygon(0% 0%, 0% 100%, 33% 76%, 52% 100%, 68% 91%, 49% 67%, 78% 64%)",
      "transition:transform 240ms cubic-bezier(.2,.7,.3,1),opacity 120ms linear",
      "will-change:transform",
      "filter:drop-shadow(0 1px 2px rgba(0,0,0,.45))",
    ].join(";");
    (document.documentElement || document.body).appendChild(el);
    return el;
  }

  function place(el, x, y) {
    el.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
    el.style.opacity = "1";
  }

  function move(x, y) {
    lastX = Math.round(x);
    lastY = Math.round(y);
    place(ensurePointer(), lastX, lastY);
  }

  function ripple(x, y) {
    const ring = document.createElement("div");
    ring.setAttribute("aria-hidden", "true");
    ring.style.cssText = [
      "position:fixed",
      `left:${Math.round(x) - 14}px`,
      `top:${Math.round(y) - 14}px`,
      "width:28px",
      "height:28px",
      "border-radius:50%",
      "border:2px solid #1a73e8",
      "z-index:2147483647",
      "pointer-events:none",
      "opacity:.9",
      "transform:scale(.4)",
      "transition:transform 400ms ease-out,opacity 400ms ease-out",
    ].join(";");
    (document.documentElement || document.body).appendChild(ring);
    requestAnimationFrame(() => {
      ring.style.transform = "scale(1.6)";
      ring.style.opacity = "0";
    });
    setTimeout(() => ring.remove(), 500);
  }

  document.addEventListener(
    "oc-cursor",
    (event) => {
      const detail = (event && event.detail) || {};
      if (detail.action === "hide") {
        const el = document.getElementById(ID);
        if (el) el.style.opacity = "0";
        return;
      }
      if (typeof detail.x !== "number" || typeof detail.y !== "number") return;
      move(detail.x, detail.y);
      if (detail.action === "click") setTimeout(() => ripple(detail.x, detail.y), 160);
    },
    true,
  );

  // Keep the pointer alive: some pages re-render their root and drop loose nodes.
  const observer = new MutationObserver(() => {
    if (lastX === null) return;
    const el = document.getElementById(ID);
    if (el && el.isConnected) return;
    if (!document.documentElement) return;
    place(ensurePointer(), lastX, lastY);
  });
  try {
    observer.observe(document.documentElement, { childList: true });
  } catch {
    /* ignore */
  }
})();
