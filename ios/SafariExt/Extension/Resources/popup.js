const $ = (id) => document.getElementById(id);
const names = Object.fromEntries(UNDERTITLE_LANGUAGES.concat([["en", "English"]]));
function fill(select, list) {
  for (const [code, name] of list) {
    const o = document.createElement("option"); o.value = code; o.textContent = name; select.appendChild(o);
  }
}
fill($("source"), [["", "Detect automatically"], ["en", "English"]].concat(UNDERTITLE_LANGUAGES));
fill($("lang"), UNDERTITLE_LANGUAGES.concat([["en", "English"]]));

let settings = {};
async function load() {
  settings = await browser.storage.local.get(["target", "source", "color", "lastSource"]);
  $("source").value = settings.source || "";
  $("lang").value = settings.target || "zh";
  setColor(settings.color || "yellow", false);
  checkPair();
}

function setColor(c, save = true) {
  $("yellow").classList.toggle("on", c === "yellow");
  $("white").classList.toggle("on", c === "white");
  if (save) browser.storage.local.set({ color: c });
}

// Is the language pack for this pair on the iPhone? (asks the app's native part)
async function checkPair() {
  const source = $("source").value || settings.lastSource || "";
  const target = $("lang").value;
  $("download").style.display = "none";
  if (!source) { $("status").textContent = "Language will be detected when a video plays."; return; }
  const label = `${names[source] || source} → ${names[target] || target}`;
  if (source === target) { $("status").textContent = "Subtitles are already in this language."; return; }
  $("status").textContent = `Checking ${label}…`;
  try {
    const r = await browser.runtime.sendMessage({ type: "status", source, target });
    if (r.status === "installed") $("status").textContent = `✓ ${label} ready`;
    else if (r.status === "supported") { $("status").textContent = `${label} needs a one-time download.`; $("download").style.display = "block"; }
    else if (r.status === "unsupported") $("status").textContent = `${label} isn't offered by Apple's translation.`;
    else $("status").textContent = r.error || "Couldn't check.";
  } catch (e) { $("status").textContent = "Couldn't check: " + e; }
}

// Downloads need Apple's download sheet, which only an app can show: open the app on that pair.
$("download").addEventListener("click", () => {
  const source = $("source").value || settings.lastSource;
  const url = `undertitle-web://download?source=${encodeURIComponent(source)}&target=${encodeURIComponent($("lang").value)}`;
  browser.tabs.create({ url }).catch(() => { window.location.href = url; });
});

$("source").addEventListener("change", () => { browser.storage.local.set({ source: $("source").value }); checkPair(); });
$("lang").addEventListener("change", () => { browser.storage.local.set({ target: $("lang").value }); checkPair(); });
$("yellow").addEventListener("click", () => setColor("yellow"));
$("white").addEventListener("click", () => setColor("white"));
load();
