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

  /** Plain text of a WebVTT cue: tags like <i> removed, lines kept. */
  function cuePlain(text) {
    return String(text || "").replace(/<[^>]+>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ");
  }

  /** The cue we show: the original English lines, then the translation as its own styled line. */
  function dualCueText(original, translation) {
    return `${original}\n<c.undertitle>${translation.replace(/</g, "&lt;")}</c>`;
  }

  /** A subtitle track's language tag as Apple Translation names it ("en-US" → "en", "zh-TW" → "zh-Hant"). */
  function baseLanguage(tag) {
    const t = String(tag || "").trim().replace("_", "-");
    if (!t || /^(und|unknown|mul|zxx)$/i.test(t)) return "";
    const [base, ...rest] = t.split("-");
    const b = base.toLowerCase();
    if (b === "zh") return rest.some((r) => /^(hant|tw|hk|mo)$/i.test(r)) ? "zh-Hant" : "zh";
    return b;
  }

  /**
   * What to do with a cue, given the original text we remembered for it (or undefined) and its current text.
   * "ours": it already shows original + translation. "reset": the site put the original back; re-apply.
   * "new": a cue we haven't seen, or the site gave it a different line; remember its text as the original.
   * The original is only ever taken from text without our translation, so nothing can stack up.
   */
  function cueState(original, current, marker = "undertitle") {
    if (original === undefined) return String(current).includes(marker) ? "ours" : "new";
    if (current === original) return "reset";
    if (cuePlain(current).startsWith(cuePlain(original).trim()) || String(current).includes(marker)) return "ours";
    return "new";
  }

  const Core = { SELECTORS, normalize, placement, cuePlain, dualCueText, baseLanguage, cueState };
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
    const vids = Array.from(document.querySelectorAll("video"));
    const tracks = vids.flatMap((v) => Array.from(v.textTracks || []))
      .map((t) => `${t.kind}/${t.language || "?"}/${t.mode}/${t.cues ? t.cues.length : "-"}`);
    return `videos ${vids.length}; tracks: ${tracks.join(" ") || "none"}; classes: ` + (Array.from(seen.keys()).slice(0, 6).join(", ") || "none");
  }

  function updateBadge() {
    const age = (Date.now() - state.started) / 1000;
    let text;
    if (state.found) {
      text = `Undertitle ${VERSION} ✓ subtitles found (${state.selector})\ntranslated ${state.translations}, waiting ${T.pending.size}` +
        (state.error ? `\n⚠️ ${state.error}` : "") + (state.translations === 0 ? `\n${T.summary}` : "");
      if (!state.error && state.translations > 3 && age > 20) { badge.style.display = "none"; return; }
    } else {
      text = `Undertitle ${VERSION}: looking for subtitles…\n${trackSummary()}\n${candidatesSummary()}`;
    }
    badge.style.display = "block";
    badge.textContent = text;
  }

  /** Resolves to the translation, or null when the line is already in the target language. */
  function translate(text, source = "", context = "") {
    const lang = target;
    if (cache.has(text)) return Promise.resolve(cache.get(text));
    const timeout = new Promise((_, rej) => setTimeout(() => rej(new Error("no reply in 8 s (extension background / app)")), 8000));
    return Promise.race([browser.runtime.sendMessage({ type: "translate", text, target: lang, source, context }), timeout]).then((r) => {
      if (lang !== target) throw new Error("language changed");
      if (r && r.same) { cache.set(text, null); return null; }
      if (r && r.translation) { cache.set(text, r.translation); state.translations++; state.error = ""; return r.translation; }
      throw new Error((r && r.error) || "no reply");
    });
  }

  // ---------- video text tracks (Safari draws these itself, also in full screen) ----------
  // We never change which track is showing (that fought Prime's player and made subtitles flash).
  // Instead we add the translation into the text of the cues of the track Prime is showing.
  const VERSION = "v8";
  const T = { cues: 0, translated: 0, edited: new WeakMap(), originals: new Map(), trans: new WeakMap(), pending: new Set(), styled: false, summary: "" };

  // Target language, chosen in the extension's popup (Safari's extension menu). Changing it re-translates.
  let target = "zh";
  let highlight = false; // false: translation looks exactly like the original subtitle
  browser.storage.local.get(["target", "highlight"]).then((r) => {
    if (r && r.target) target = r.target;
    highlight = !!(r && r.highlight); applyCueStyle();
  }).catch(() => {});
  browser.storage.onChanged.addListener((changes) => {
    if (changes.highlight) { highlight = !!changes.highlight.newValue; applyCueStyle(); }
  });
  let cueStyle;
  function applyCueStyle() {
    if (!cueStyle) { cueStyle = document.createElement("style"); (document.head || document.documentElement).appendChild(cueStyle); }
    cueStyle.textContent = highlight ? "::cue(.undertitle){color:rgb(255,237,140)}" : "";
  }
  browser.storage.onChanged.addListener((changes) => {
    if (!changes.target) return;
    target = changes.target.newValue || "zh";
    cache.clear(); state.error = ""; T.translated = 0;
    for (const [cue, original] of T.originals) { cue.text = original; T.trans.delete(cue); }
    T.originals.clear();
  });

  function trackSummary() {
    return Array.from(document.querySelectorAll("video")).map((v, i) =>
      Array.from(v.textTracks || []).map((t) => {
        const active = t.activeCues ? Array.from(t.activeCues).map((c) => cuePlain(c.text).slice(0, 40)) : [];
        return `v${i} ${t.kind}/${t.label || "-"}/${t.language || "?"}/${t.mode}/cues ${t.cues ? t.cues.length : "-"}` +
          (active.length ? ` active: ${JSON.stringify(active)}` : "");
      }).join(" | ") || `v${i} no tracks`).join(" || ") || "no video";
  }

  function trackTick() {
    const tracks = Array.from(document.querySelectorAll("video")).flatMap((v) => Array.from(v.textTracks || []));
    const showing = tracks.filter((t) => t.mode === "showing" && t.cues);
    T.summary = trackSummary();
    if (!showing.length) return false;
    if (!cueStyle) applyCueStyle();
    let total = 0;
    for (const track of showing) {
      const video = Array.from(document.querySelectorAll("video")).find((v) => Array.from(v.textTracks).includes(track));
      const now = video ? video.currentTime : 0;
      const cues = Array.from(track.cues);
      total += cues.length;
      for (const c of cues) {
        if (c.endTime < now - 1 || c.startTime > now + 120) continue;
        if (T.pending.has(c)) continue;
        const z = T.trans.get(c);
        if (z && cuePlain(c.text).includes(z)) continue;   // our translation is there, whatever Safari did to the markup
        const st = cueState(T.originals.get(c), c.text);
        if (st === "ours") continue;
        if (st === "new") T.originals.set(c, c.text);
        const original = T.originals.get(c);                // always the site's own text, never ours
        const plain = cuePlain(original).trim();
        const en = normalize(plain.split("\n"));
        if (!en || T.pending.size >= 3) continue;
        T.pending.add(c);
        const context = cues.slice(0, 40).map((x) => cuePlain(T.originals.get(x) || x.text)).join(" ").slice(0, 600);
        translate(en, baseLanguage(track.language), context).then((zh) => {
          if (T.originals.get(c) !== original) return;    // the site gave this cue another line meanwhile
          if (zh === null) return;                         // already in the target language
          const text = dualCueText(original, zh);          // set, never append
          T.trans.set(c, zh);
          if (c.text !== text) { c.text = text; T.translated++; }
        }).catch((e) => { state.error = String(e.message || e).slice(0, 120); })
          .finally(() => T.pending.delete(c));
      }
    }
    T.cues = total;
    state.found = true;
    state.selector = `video track · cues ${total}`;
    state.translations = T.translated;
    return true;
  }

  // Diagnostics to the app's log (read on the Mac with devicectl), every 3 s while on a video page.
  let lastLog = "";
  setInterval(() => {
    if (!document.querySelector("video")) return;
    const line = `${VERSION} ${location.host}${location.pathname.slice(0, 30)} found=${state.found} translated=${T.translated} err=${state.error || "-"} :: ${T.summary || trackSummary()} :: classes ${candidatesSummary()}`;
    if (line === lastLog) return;
    lastLog = line;
    browser.runtime.sendMessage({ type: "log", text: line }).catch(() => {});
  }, 3000);

  function tick() {
    ensureNodes();
    try { if (trackTick()) { line.style.display = "none"; updateBadge(); return; } }
    catch (e) { state.error = "track: " + String(e.message || e).slice(0, 100); }
    const found = findCaptions();
    if (!found) { line.style.display = "none"; updateBadge(); return; }
    state.found = true; state.selector = found.sel;
    const text = normalize(found.els.map((e) => e.innerText));
    const rect = found.els.reduce((r, e) => {
      const b = e.getBoundingClientRect();
      return { top: Math.min(r.top, b.top), bottom: Math.max(r.bottom, b.bottom) };
    }, { top: Infinity, bottom: -Infinity });
    const size = parseFloat(getComputedStyle(found.els[0]).fontSize) || 18;
    const cs = getComputedStyle(found.els[0]);
    line.style.fontSize = size + "px";
    line.style.fontFamily = cs.fontFamily;
    line.style.fontWeight = cs.fontWeight;
    line.style.color = highlight ? "rgb(255,237,140)" : cs.color;
    const bg = getComputedStyle(found.els[0].parentElement || found.els[0]).backgroundColor;
    line.style.background = /rgba?\(0, 0, 0, 0\)|transparent/.test(cs.backgroundColor) ? bg : cs.backgroundColor;
    line.style.textShadow = cs.textShadow;

    if (text !== state.last) {
      state.last = text;
      if (!text) { line.style.display = "none"; return; }
      translate(text).then((zh) => {
        if (state.last !== text) return;
        if (zh === null) { line.style.display = "none"; return; }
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
