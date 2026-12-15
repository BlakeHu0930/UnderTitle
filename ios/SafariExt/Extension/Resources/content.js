// Undertitle content script: finds the site's subtitle text, asks for a translation,
// and draws it as a second line right under the English subtitle, inside the player.
(() => {
  // ---------- pure helpers (unit-tested with node) ----------
  const SELECTORS = [
    ".atvwebplayersdk-captions-text",          // Prime Video web player
    '[class*="captions-text"]',
    ".player-timedtext-text-container",         // Netflix
    ".ytp-caption-segment",                     // YouTube
    '[class*="caption-text"]',
    '[class*="subtitle-text"]',
  ];

  /** One subtitle as a single clean line: joined lines, collapsed spaces, speaker labels removed. */
  function normalize(lines) {
    let t = lines.map((s) => (s || "").trim()).filter(Boolean).join(" ");
    t = t.replace(/\s+/g, " ").trim();
    t = t.replace(/(^|\s)-?\s*[A-Z][A-Z .'-]{1,20}:\s+/g, "$1"); // "STILES: Hey" -> "Hey"
    t = t.replace(/^-\s*/, "").replace(/\s-\s/g, " — ");
    return t.trim();
  }

  /** Where to put our line: under the caption box, or above it if there's no room below. */
  function placement(captionRect, lineHeight, viewportHeight, gap = 4) {
    const below = captionRect.bottom + gap;
    if (below + lineHeight <= viewportHeight - 2) return { top: below, where: "below" };
    return { top: Math.max(0, captionRect.top - gap - lineHeight), where: "above" };
  }

  const Core = { SELECTORS, normalize, placement };
  if (typeof module !== "undefined" && module.exports) { module.exports = Core; return; }

  // ---------- page logic ----------
  const cache = new Map();
  const state = { selector: null, last: "", shown: "", translations: 0, error: "", started: Date.now(), found: false };
  let line, badge;

  function host() {
    return document.fullscreenElement || document.webkitFullscreenElement || document.body;
  }

  function ensureNodes() {
    const h = host();
    if (!line) {
      line = document.createElement("div");
      line.id = "undertitle-line";
      Object.assign(line.style, {
        position: "fixed", left: "50%", transform: "translateX(-50%)", zIndex: 2147483647,
        pointerEvents: "none", color: "rgb(255,237,140)", background: "rgba(0,0,0,0.55)",
        padding: "2px 10px", borderRadius: "6px", textAlign: "center", maxWidth: "92vw",
        fontFamily: "-apple-system, 'PingFang SC', sans-serif", fontWeight: "600",
        textShadow: "0 0 3px #000, 0 0 2px #000", lineHeight: "1.25", display: "none",
      });
    }
    if (!badge) {
      badge = document.createElement("div");
      badge.id = "undertitle-badge";
      Object.assign(badge.style, {
        position: "fixed", left: "8px", top: "8px", zIndex: 2147483647, pointerEvents: "none",
        font: "12px -apple-system, sans-serif", color: "#fff", background: "rgba(20,30,70,0.85)",
        padding: "4px 8px", borderRadius: "6px", maxWidth: "80vw", whiteSpace: "pre-wrap",
      });
    }
    if (line.parentNode !== h) h.appendChild(line);
    if (badge.parentNode !== h) h.appendChild(badge);
  }

  function findCaptions() {
    for (const sel of SELECTORS) {
      const els = Array.from(document.querySelectorAll(sel)).filter((e) => e.offsetParent !== null || e.getClientRects().length);
      const nonEmpty = els.filter((e) => (e.innerText || "").trim());
      if (nonEmpty.length) return { sel, els: nonEmpty };
      if (els.length && !state.selector) state.selector = sel + " (empty)";
    }
    return null;
  }

  function candidatesSummary() {
    const seen = new Map();
    document.querySelectorAll('[class*="caption"], [class*="subtitle"], [class*="timedtext"]').forEach((e) => {
      const c = String(e.className).split(/\s+/).find((x) => /caption|subtitle|timedtext/i.test(x));
      if (c) seen.set(c, (seen.get(c) || 0) + 1);
    });
    const vids = document.querySelectorAll("video").length;
    return `videos ${vids}; classes: ` + (Array.from(seen.keys()).slice(0, 6).join(", ") || "none");
  }

  function updateBadge() {
    const age = (Date.now() - state.started) / 1000;
    let text;
    if (state.found) {
      text = `Undertitle ✓ subtitles found (${state.selector})\ntranslated ${state.translations}` + (state.error ? `\n⚠️ ${state.error}` : "");
      if (!state.error && state.translations > 3 && age > 20) { badge.style.display = "none"; return; }
    } else {
      text = `Undertitle: looking for subtitles…\n${candidatesSummary()}`;
    }
    badge.style.display = "block";
    badge.textContent = text;
  }

  function translate(text) {
    if (cache.has(text)) return Promise.resolve(cache.get(text));
    return browser.runtime.sendMessage({ type: "translate", text }).then((r) => {
      if (r && r.translation) { cache.set(text, r.translation); state.translations++; state.error = ""; return r.translation; }
      throw new Error((r && r.error) || "no reply");
    });
  }

  function tick() {
    ensureNodes();
    const found = findCaptions();
    if (!found) { line.style.display = "none"; updateBadge(); return; }
    state.found = true; state.selector = found.sel;
    const text = normalize(found.els.map((e) => e.innerText));
    const rect = found.els.reduce((r, e) => {
      const b = e.getBoundingClientRect();
      return { top: Math.min(r.top, b.top), bottom: Math.max(r.bottom, b.bottom) };
    }, { top: Infinity, bottom: -Infinity });
    const size = parseFloat(getComputedStyle(found.els[0]).fontSize) || 18;
    line.style.fontSize = Math.round(size * 0.9) + "px";

    if (text !== state.last) {
      state.last = text;
      if (!text) { line.style.display = "none"; return; }
      translate(text).then((zh) => {
        if (state.last !== text) return;
        state.shown = zh; line.textContent = zh; line.style.display = "block"; position(rect);
      }).catch((e) => { state.error = String(e.message || e).slice(0, 120); });
    } else if (state.shown && line.style.display === "block") {
      position(rect);
    }
    updateBadge();
  }

  function position(rect) {
    const h = line.offsetHeight || 24;
    const p = placement(rect, h, window.innerHeight);
    line.style.top = p.top + "px";
  }

  let scheduled = false;
  const observer = new MutationObserver(() => {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(() => { scheduled = false; tick(); });
  });
  observer.observe(document.documentElement, { subtree: true, childList: true, characterData: true });
  setInterval(tick, 500);
  document.addEventListener("fullscreenchange", () => { line && line.remove(); badge && badge.remove(); tick(); });
  document.addEventListener("webkitfullscreenchange", () => { line && line.remove(); badge && badge.remove(); tick(); });
})();
