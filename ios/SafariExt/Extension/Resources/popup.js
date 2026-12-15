const $ = (id) => document.getElementById(id);
const t = (key, subs) => browser.i18n.getMessage(key, subs) || key;
document.querySelectorAll("[data-i18n]").forEach((e) => { e.textContent = t(e.dataset.i18n); });

let settings = {};
let statuses = {}; // target code -> installed | supported | unsupported, for the current source

function fill(select, list, value) {
  select.innerHTML = "";
  for (const [code, name] of list) {
    const o = document.createElement("option"); o.value = code; o.textContent = name; select.appendChild(o);
  }
  select.value = value;
}

function currentSource() { return $("source").value || settings.lastSource || "en"; }
function mark(code) {
  const s = statuses[code];
  return s === "installed" ? "✓ " : s === "supported" ? "↓ " : s === "unsupported" ? "✕ " : "";
}

function setStatus(kind, text) {
  $("statusBox").className = "status " + kind;
  $("status").textContent = text;
  $("dot").className = kind;
}

function render() {
  const auto = settings.lastSource ? t("automaticNow", [shortName(settings.lastSource)]) : t("automatic");
  fill($("source"), [["", auto]].concat(UNDERTITLE_CODES.map((c) => [c, languageName(c)])), settings.source || "");
  fill($("lang"), UNDERTITLE_CODES.filter((c) => c !== currentSource()).map((c) => [c, mark(c) + languageName(c)]), settings.target || "zh");
  const color = settings.color || "yellow";
  $("yellow").classList.toggle("on", color === "yellow");
  $("white").classList.toggle("on", color === "white");
  $("colorName").textContent = t(color);
  const src = shortName(currentSource()), tgt = shortName($("lang").value), st = statuses[$("lang").value];
  $("download").style.display = "none";
  if (st === "installed") setStatus("ok", t("statusReady", [src, tgt]));
  else if (st === "supported") {
    setStatus("warn", t("statusMissing", [src, tgt]));
    $("download").style.display = "block";
    $("download").textContent = t("downloadButton", [tgt]);
  } else if (st === "unsupported") setStatus("", t("statusUnsupported", [src, tgt]));
  else setStatus("", t("checking"));
}

async function refreshStatuses() {
  try {
    const r = await browser.runtime.sendMessage({ type: "statuses", source: currentSource(), targets: UNDERTITLE_CODES });
    statuses = (r && r.statuses) || {};
  } catch (e) { statuses = {}; setStatus("", t("couldntCheck")); return; }
  render();
}

async function save(obj) { Object.assign(settings, obj); await browser.storage.local.set(obj); }

$("source").addEventListener("change", async () => { await save({ source: $("source").value }); render(); refreshStatuses(); });
$("lang").addEventListener("change", async () => { await save({ target: $("lang").value }); render(); });
$("yellow").addEventListener("click", async () => { await save({ color: "yellow" }); render(); });
$("white").addEventListener("click", async () => { await save({ color: "white" }); render(); });

// Only an app can show Apple's download sheet: open Undertitle Web on this pair; it starts the download at once.
$("download").addEventListener("click", () => {
  const url = `undertitle-web://download?source=${encodeURIComponent(currentSource())}&target=${encodeURIComponent($("lang").value)}`;
  browser.tabs.create({ url }).catch(() => { window.location.href = url; });
});
document.addEventListener("visibilitychange", () => { if (!document.hidden) refreshStatuses(); });

browser.storage.local.get(["target", "source", "color", "lastSource"]).then((s) => { settings = s; render(); refreshStatuses(); });
