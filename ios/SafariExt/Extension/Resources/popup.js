const select = document.getElementById("lang");
for (const [code, name] of UNDERTITLE_LANGUAGES) {
  const o = document.createElement("option");
  o.value = code; o.textContent = name; select.appendChild(o);
}
browser.storage.local.get("target").then(({ target }) => { select.value = target || "zh"; });
select.addEventListener("change", () => browser.storage.local.set({ target: select.value }));

const hl = document.getElementById("hl");
browser.storage.local.get("highlight").then(({ highlight }) => { hl.checked = !!highlight; });
hl.addEventListener("change", () => browser.storage.local.set({ highlight: hl.checked }));
