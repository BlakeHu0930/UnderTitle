const $ = (id) => document.getElementById(id);
const ALL = UNDERTITLE_LANGUAGES.concat([["en", "English"]]);
const names = Object.fromEntries(ALL);
let settings = {};
let statuses = {}; // target code -> installed | supported | unsupported, for the current source

function fill(select, list, value) {
  select.innerHTML = "";
  for (const [code, name, mark] of list) {
    const o = document.createElement("option");
    o.value = code; o.textContent = mark ? `${mark} ${name}` : name;
    select.appendChild(o);
  }
  select.value = value;
}

function currentSource() { return $("source").value || settings.lastSource || "en"; }

function mark(code) {
  const s = statuses[code];
  if (code === currentSource()) return "";
  return s === "installed" ? "✓" : s === "supported" ? "↓" : s === "unsupported" ? "✕" : "";
}

function render() {
  const detected = settings.lastSource ? ` (now: ${names[settings.lastSource] || settings.lastSource})` : "";
  fill($("source"), [["", "Automatic" + detected]].concat(ALL.map(([c, n]) => [c, n])), settings.source || "");
  fill($("lang"), ALL.filter(([c]) => c !== currentSource()).map(([c, n]) => [c, n, mark(c)]), settings.target || "zh");
  $("yellow").classList.toggle("on", (settings.color || "yellow") === "yellow");
  $("white").classList.toggle("on", settings.color === "white");
  const src = currentSource(), tgt = $("lang").value, st = statuses[tgt];
  const pair = `${names[src] || src} → ${names[tgt] || tgt}`;
  $("status").className = ""; $("download").style.display = "none";
  if (st === "installed") $("status").textContent = `✓ ${pair} is downloaded and ready.`;
  else if (st === "supported") {
    $("status").className = "missing";
    $("status").textContent = `↓ ${pair} isn't downloaded yet. The app opens to download it once; then come back, translation starts by itself.`;
    $("download").style.display = "block";
    $("download").textContent = `Download ${names[tgt] || tgt}`;
  } else if (st === "unsupported") $("status").textContent = `✕ Apple's translation doesn't offer ${pair}.`;
  else $("status").textContent = "Checking language packs…";
}

async function refreshStatuses() {
  try {
    const r = await browser.runtime.sendMessage({ type: "statuses", source: currentSource(), targets: ALL.map(([c]) => c) });
    statuses = (r && r.statuses) || {};
  } catch (e) { statuses = {}; $("status").textContent = "Couldn't check language packs: " + e; return; }
  render();
}

async function load() {
  settings = await browser.storage.local.get(["target", "source", "color", "lastSource"]);
  render();
  refreshStatuses();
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

// Re-check when the menu is reopened after a download.
document.addEventListener("visibilitychange", () => { if (!document.hidden) refreshStatuses(); });
load();
