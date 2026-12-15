// Undertitle content script: finds the site's subtitle text, asks for a translation,
// and draws it as a second line right under the English subtitle, inside the player.
(() => {
  // ---------- pure helpers (unit-tested with node) ----------
  const SELECTORS = [
    ".atvwebplayersdk-captions-text",          // Prime Video web player
    ".ytp-caption-segment",                     // YouTube (most specific first: one element per text run)
    ".player-timedtext-text-container",         // Netflix
    '[class*="captions-text"]',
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
      const els = Array.from(document.querySelectorAll(sel))
        .filter((e) => !e.closest("[data-undertitle]"))
        .filter((e) => e.offsetParent !== null || e.getClientRects().length);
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
    if (state.found && state.missing) {
      const m = state.missing;
      badge.style.display = "block";
      const names = [shortName(m.source), shortName(m.target)];
      badge.textContent = browser.i18n.getMessage(m.kind === "unsupported" ? "badgeUnsupported" : "badgeMissing", names);
      return;
    }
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
    if (state.missing && state.missing.target === lang && Date.now() < state.missing.until) return Promise.reject(new Error("missing"));
    if (sourceOverride) source = sourceOverride;
    if (cache.has(text)) return Promise.resolve(cache.get(text));
    const timeout = new Promise((_, rej) => setTimeout(() => rej(new Error("no reply in 8 s (extension background / app)")), 8000));
    return Promise.race([browser.runtime.sendMessage({ type: "translate", text, target: lang, source, context }), timeout]).then((r) => {
      if (lang !== target) throw new Error("language changed");
      if (r && r.source && r.source !== state.lastSource) {
        state.lastSource = r.source;
        browser.storage.local.set({ lastSource: r.source }).catch(() => {});
      }
      if (r && r.same) { cache.set(text, null); return null; }
      if (r && r.missing) {
        state.missing = { source: r.source, target: lang, until: Date.now() + 4000, kind: r.missing };
        throw new Error("missing");
      }
      state.missing = null;
      if (r && r.translation) { cache.set(text, r.translation); state.translations++; state.error = ""; return r.translation; }
      throw new Error((r && r.error) || "no reply");
    });
  }

  // ---------- video text tracks (Safari draws these itself, also in full screen) ----------
  // We never change which track is showing (that fought Prime's player and made subtitles flash).
  // Instead we add the translation into the text of the cues of the track Prime is showing.
  const VERSION = "v1.0";
  const T = { cues: 0, translated: 0, edited: new WeakMap(), originals: new Map(), trans: new WeakMap(), pending: new Set(), styled: false, summary: "" };

  // Target language, chosen in the extension's popup (Safari's extension menu). Changing it re-translates.
  let target = "zh";
  // Settings from the extension menu: translation color ("yellow" default, or "white" = like the original)
  // and the subtitle language ("" = detect automatically).
  let color = "yellow";
  let sourceOverride = "";
  const YELLOW = "rgb(255,237,140)";
  browser.storage.local.get(["target", "color", "source"]).then((r) => {
    if (r && r.target) target = r.target;
    color = (r && r.color) || "yellow"; sourceOverride = (r && r.source) || "";
    applyCueStyle();
  }).catch(() => {});
  browser.storage.onChanged.addListener((changes) => {
    if (changes.color) { color = changes.color.newValue || "yellow"; applyCueStyle(); restyleDom(); }
    if (changes.source) { sourceOverride = changes.source.newValue || ""; retranslateAll(); }
  });
  let cueStyle;
  function applyCueStyle() {
    if (!cueStyle) { cueStyle = document.createElement("style"); (document.head || document.documentElement).appendChild(cueStyle); }
    cueStyle.textContent = color === "yellow" ? `::cue(.undertitle){color:${YELLOW}}` : "";
  }
  browser.storage.onChanged.addListener((changes) => {
    if (!changes.target) return;
    target = changes.target.newValue || "zh";
    retranslateAll();
  });
  function retranslateAll() {
    cache.clear(); state.error = ""; T.translated = 0; state.last = ""; removeDom();
    for (const [cue, original] of T.originals) { cue.text = original; T.trans.delete(cue); }
    T.originals.clear();
  }

  function trackSummary() {
    return Array.from(document.querySelectorAll("video")).map((v, i) =>
      Array.from(v.textTracks || []).map((t) => {
        const active = t.activeCues ? Array.from(t.activeCues).map((c) => cuePlain(c.text).slice(0, 40)) : [];
        return `v${i} ${t.kind}/${t.label || "-"}/${t.language || "?"}/${t.mode}/cues ${t.cues ? t.cues.length : "-"}` +
          (active.length ? ` active: ${JSON.stringify(active)}` : "");
      }).join(" | ") || `v${i} no tracks`).join(" || ") || "no video";
  }

  // Safari draws track subtitles flush with the bottom edge; give them a little room, unless the site placed them.
  function liftCue(c) {
    if (!("snapToLines" in c) || c.line !== "auto") return;
    try { c.snapToLines = false; c.line = 91; c.lineAlign = "end"; } catch (e) {}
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
          liftCue(c);
        }).catch((e) => { if (String(e.message) !== "missing") state.error = String(e.message || e).slice(0, 120); })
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
    if (!found) { line.style.display = "none"; removeDom(); state.last = ""; state.shown = null; updateBadge(); return; }
    state.found = true; state.selector = found.sel;
    shrinkPageCaptions(found.els);
    const text = normalize(found.els.map((e) => e.innerText));
    if (text !== state.last) {
      state.last = text;
      if (!text) { removeDom(); return; }
      // Keep our line's space while the new translation comes, so the box keeps its size and doesn't jump.
      if (document.querySelector("[data-undertitle]")) { state.shown = BLANK; insertDom(found, BLANK); }
      translate(text).then((zh) => {
        if (state.last !== text) return;
        state.shown = zh;
        if (zh === null) removeDom(); else insertDom(findCaptions(), zh);
      }).catch((e) => { if (String(e.message) !== "missing") state.error = String(e.message || e).slice(0, 120); });
    } else if (state.shown) {
      insertDom(found, state.shown); // the site may have re-drawn its captions
    }
    updateBadge();
  }

  // Page captions (YouTube, Netflix…): put the translation inside the site's own caption box, as a copy of
  // its last caption line, so it gets exactly the same font, size and background, just one line lower.
  const BLANK = "\u00a0";
  function insertDom(found, zh) {
    if (!found || !found.els.length) return;
    const last = found.els[found.els.length - 1];
    const parent = last.parentElement;
    const lineEl = parent && parent !== document.body && parent.children.length <= 4 && !parent.matches("video, body") ? parent : last;
    const box = lineEl.parentElement;
    if (!box) return;
    let ours = box.querySelector(":scope > [data-undertitle]");
    if (ours && ours.dataset.text === zh) { if (box.lastElementChild !== ours) box.appendChild(ours); pinBottom(box); return; }
    if (ours) ours.remove();
    ours = lineEl.cloneNode(true);
    ours.setAttribute("data-undertitle", "1");
    ours.dataset.text = zh;
    ours.querySelectorAll("[id]").forEach((e) => e.removeAttribute("id"));
    ours.removeAttribute("id");
    const segs = ours === last ? [ours] : Array.from(ours.querySelectorAll("*")).filter((e) => !e.children.length);
    const target = segs[0] || ours;
    segs.slice(1).forEach((e) => e.remove());
    target.textContent = zh;
    if (getComputedStyle(lineEl).display.startsWith("inline")) ours.style.display = "block";
    ours.style.pointerEvents = "none";
    lineEl.after(ours);
    unifyBox(box, last);
    pinBottom(box);
    restyleDom();
  }

  // In the page player, pin the caption box at a fixed spot near the bottom of the video, whatever the site
  // does when its controls show or hide (that made it move up and down). It may cover the progress bar.
  function pinBottom(box) {
    const win = box.parentElement;
    if (!win || win === document.body || document.fullscreenElement || document.webkitFullscreenElement) return;
    const video = document.querySelector("video");
    const holder = win.offsetParent;
    if (!video || !holder || getComputedStyle(win).position !== "absolute") return;
    const v = video.getBoundingClientRect(), h = holder.getBoundingClientRect();
    if (!v.height) return;
    const px = Math.round(h.bottom - v.bottom + Math.max(4, v.height * 0.025)) + "px";
    if (win.style.getPropertyValue("--ut-bottom") !== px) win.style.setProperty("--ut-bottom", px);
    win.classList.add("ut-pin");
  }

  // Sites like YouTube give every caption run its own square background, so our line became a second,
  // differently sized bar. Instead: one rounded box around both lines, centered, like the full-screen look.
  function unifyBox(box, seg) {
    if (box.classList.contains("ut-box")) return;
    const bg = getComputedStyle(seg).backgroundColor;
    if (!bg || bg === "transparent" || bg === "rgba(0, 0, 0, 0)") return; // site draws no bars: nothing to fix
    if (!document.getElementById("ut-box-style")) {
      const st = document.createElement("style");
      st.id = "ut-box-style";
      st.textContent = `
        .ut-box { display: inline-block !important; background: var(--ut-bg) !important; border-radius: 10px !important;
                  padding: .25em .6em !important; text-align: center !important; box-sizing: border-box !important; }
        .ut-box > * { display: block !important; text-align: center !important; }
        .ut-box * { background: transparent !important; box-shadow: none !important; }
        .ut-win { text-align: center !important; }
        .ut-pin { bottom: var(--ut-bottom) !important; top: auto !important; margin-bottom: 0 !important; transition: none !important; }`;
      (document.head || document.documentElement).appendChild(st);
    }
    box.style.setProperty("--ut-bg", bg);
    box.classList.add("ut-box");
    if (box.parentElement) box.parentElement.classList.add("ut-win");
  }

  function restyleDom() {
    document.querySelectorAll("[data-undertitle]").forEach((o) => {
      const leaf = Array.from(o.querySelectorAll("*")).find((e) => !e.children.length) || o;
      leaf.style.color = color === "yellow" ? YELLOW : "";
    });
  }

  // With two lines, the site's caption size is too big for the small in-page player: shrink both lines a bit.
  // (Full screen uses Safari's own subtitle rendering, which already looks right.)
  const PAGE_SCALE = 0.8;
  function shrinkPageCaptions(els) {
    if (document.fullscreenElement || document.webkitFullscreenElement) return;
    for (const el of els) {
      if (el.dataset.utSet && el.style.fontSize === el.dataset.utSet) continue;
      const px = parseFloat(getComputedStyle(el).fontSize);
      if (!px) continue;
      const v = Math.round(px * PAGE_SCALE * 10) / 10 + "px";
      el.style.fontSize = v; el.dataset.utSet = v;
    }
  }

  function removeDom() {
    document.querySelectorAll("[data-undertitle]").forEach((o) => o.remove());
    document.querySelectorAll(".ut-box").forEach((b) => b.classList.remove("ut-box"));
    document.querySelectorAll(".ut-win").forEach((b) => b.classList.remove("ut-win"));
    document.querySelectorAll(".ut-pin").forEach((w) => w.classList.remove("ut-pin"));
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
