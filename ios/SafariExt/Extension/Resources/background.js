// Relays translation requests from the page to the app's native handler (Apple Translation, on the device).
browser.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg || msg.type !== "translate") return;
  browser.runtime
    .sendNativeMessage("app.undertitle.web.mga42", { text: msg.text })
    .then((r) => sendResponse(r || { error: "empty reply" }))
    .catch((e) => sendResponse({ error: String(e && e.message ? e.message : e) }));
  return true; // async response
});
