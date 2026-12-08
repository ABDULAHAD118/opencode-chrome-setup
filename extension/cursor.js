// Visible agent cursor: a fake pointer rendered into the page, animated to
// whatever the agent is about to touch. Page scripts (and the agent) drive it by
// dispatching a DOM CustomEvent:
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { x, y } }));
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { x, y, action: "click" } }));
//   document.dispatchEvent(new CustomEvent("oc-cursor", { detail: { action: "hide" } }));
(() => {
  if (window.__ocCursorInstalled) return;
  window.__ocCursorInstalled = true;

  let pointer = null;
  let hidesAt = 0;

  function ensurePointer() {
    if (pointer && pointer.isConnected) return pointer;
    pointer = document.createElement("div");
    pointer.id = "__oc_cursor";
    pointer.setAttribute("aria-hidden", "true");
    pointer.style.cssText = [
      "position:fixed",
      "left:0",
      "top:0",
      "width:20px",
      "height:20px",
      "z-index:2147483647",
      "pointer-events:none",
      "opacity:0",
      "background:#1a73e8",
      "clip-path:polygon(0% 0%, 0% 100%, 33% 76%, 52% 100%, 68% 91%, 49% 67%, 78% 64%)",
      "transition:transform 240ms cubic-bezier(.2,.7,.3,1),opacity 120ms linear",
      "will-change:transform",
      "filter:drop-shadow(0 1px 2px rgba(0,0,0,.4))",
    ].join(";");
    // No innerHTML: Trusted Types pages (Google properties) reject it.
    (document.body || document.documentElement).appendChild(pointer);
    return pointer;
  }

  function move(x, y) {
    const el = ensurePointer();
    el.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
    el.style.opacity = "1";
    hidesAt = Date.now() + 60000;
  }

  function ripple(x, y) {
    const ring = document.createElement("div");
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
    (document.body || document.documentElement).appendChild(ring);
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
        if (pointer) pointer.style.opacity = "0";
        return;
      }
      if (typeof detail.x !== "number" || typeof detail.y !== "number") return;
      move(detail.x, detail.y);
      if (detail.action === "click") {
        setTimeout(() => ripple(detail.x, detail.y), 160);
      }
    },
    true,
  );
})();
