browser.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  browser.runtime
    .sendNativeMessage("com.local.SpaceLookUp", message)
    .then((response) => sendResponse(response))
    .catch((error) => sendResponse({ ok: false, error: String(error) }));
  return true;
});
