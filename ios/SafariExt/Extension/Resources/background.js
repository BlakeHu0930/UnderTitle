// Relays messages from the page (translate / log) to the app's native handler.
browser.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg || (msg.type !== "translate" && msg.type !== "log")) return;
  browser.runtime
    .sendNativeMessage("app.undertitle.web.mga42", msg)
    .then((r) => sendResponse(r || { error: "empty reply" }))
    .catch((e) => sendResponse({ error: String(e && e.message ? e.message : e) }));
  return true; // async response
});
