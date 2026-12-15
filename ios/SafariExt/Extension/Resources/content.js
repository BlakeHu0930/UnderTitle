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

  const Core = { SELECTORS, normalize, placement, cuePlain, dualCueText };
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

  // ---------- video text tracks (Safari draws these itself, also in full screen) ----------
  const T = { source: null, ours: null, done: new Map(), pending: 0, cues: 0, translated: 0, styled: false };

  function sourceTrack(video) {
    const all = Array.from(video.textTracks || []).filter((t) => t !== T.ours && t.label !== "Undertitle");
    // The subtitle track the user turned on: showing, or the one we hid ourselves.
    return all.find((t) => t.mode === "showing") || (T.source && all.includes(T.source) && T.source.mode === "hidden" ? T.source : null);
  }

  function trackTick() {
    const video = Array.from(document.querySelectorAll("video")).find((v) => v.textTracks && v.textTracks.length);
    if (!video) return false;
    const src = sourceTrack(video);
    if (!src) {
      if (T.ours) T.ours.mode = "disabled"; // subtitles turned off in the player
      return Array.from(video.textTracks).some((t) => t.label !== "Undertitle");
    }
    if (!T.styled) {
      const st = document.createElement("style");
      st.textContent = "::cue(.undertitle){color:rgb(255,237,140)}";
      (document.head || document.documentElement).appendChild(st);
      T.styled = true;
    }
    if (src !== T.source) { T.source = src; T.done.clear(); if (T.ours) clearOurs(); }
    if (!T.ours || !Array.from(video.textTracks).includes(T.ours)) {
      T.ours = video.addTextTrack("subtitles", "Undertitle", src.language || "en");
      T.done.clear();
    }
    const cues = Array.from(src.cues || []);
    T.cues = cues.length;
    // Translate cues around the playhead first, two at a time.
    const now = video.currentTime;
    const todo = cues.filter((c) => c.endTime >= now - 1 && c.startTime <= now + 120 && !T.done.has(key(c)))
      .sort((a, b) => a.startTime - b.startTime);
    for (const c of todo) {
      if (T.pending >= 2) break;
      const k = key(c);
      const original = cuePlain(c.text).trim();
      const en = normalize(original.split("\n"));
      if (!en) { T.done.set(k, null); continue; }
      T.done.set(k, "pending"); T.pending++;
      translate(en).then((zh) => {
        const cue = new VTTCue(c.startTime, c.endTime, dualCueText(original, zh));
        cue.line = c.line; cue.snapToLines = c.snapToLines; cue.align = c.align || "center";
        T.ours.addCue(cue); T.done.set(k, cue); T.translated++;
      }).catch((e) => { T.done.delete(k); state.error = String(e.message || e).slice(0, 120); })
        .finally(() => { T.pending--; });
    }
    // Show ours instead of the original, once we have something to show.
    if (T.translated > 0) {
      if (src.mode === "showing") src.mode = "hidden";
      if (T.ours.mode !== "showing") T.ours.mode = "showing";
    }
    state.found = true;
    state.selector = `video track ${src.language || ""} · cues ${T.cues}`;
    state.translations = T.translated;
    return true;
  }

  function key(c) { return `${c.startTime.toFixed(2)}|${c.text}`; }
  function clearOurs() { Array.from(T.ours.cues || []).forEach((c) => T.ours.removeCue(c)); }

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
