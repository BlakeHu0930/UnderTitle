// Languages Apple Translation offers (identifiers as Apple uses them). Names come from Intl in the
// phone's language, plus each language's own name.
const UNDERTITLE_CODES = ["zh", "zh-Hant", "en", "ja", "ko", "es", "fr", "de", "it", "pt", "ru", "ar", "hi", "vi", "th", "id", "tr", "pl", "nl", "uk"];
const UI_LANG = (browser.i18n && browser.i18n.getUILanguage && browser.i18n.getUILanguage()) || navigator.language || "en";
function languageName(code) {
  const tag = code === "zh" ? "zh-Hans" : code;
  try {
    const local = new Intl.DisplayNames([UI_LANG], { type: "language" }).of(tag);
    const own = new Intl.DisplayNames([tag], { type: "language" }).of(tag);
    return local && own && local !== own ? `${local} · ${own}` : (local || own || code);
  } catch (e) { return code; }
}
function shortName(code) {
  const tag = code === "zh" ? "zh-Hans" : code;
  try { return new Intl.DisplayNames([UI_LANG], { type: "language" }).of(tag) || code; } catch (e) { return code; }
}
