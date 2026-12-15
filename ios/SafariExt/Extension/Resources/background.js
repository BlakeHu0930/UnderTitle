// Relays messages from the page (translate / log) to the app's native handler.
// Safari prefers a returned Promise over sendResponse + `return true`.
browser.runtime.onMessage.addListener((msg) => {
  if (!msg || (msg.type !== "translate" && msg.type !== "log" && msg.type !== "status")) return;
  return browser.runtime
    .sendNativeMessage("app.undertitle.web.mga42", msg)
    .then((r) => r || { error: "empty reply from app" })
    .catch((e) => ({ error: "native: " + String(e && e.message ? e.message : e) }));
});
