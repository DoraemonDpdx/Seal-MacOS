const api = globalThis.browser ?? globalThis.chrome;
const HOST = "com.doraemondpdx.seal";

// Tells Seal this browser has the extension, so the app can show it as installed.
function hello() {
  Promise.resolve(api.runtime.sendNativeMessage(HOST, { type: "hello" })).catch(() => {});
}

function badge(tabId, count) {
  api.action.setBadgeText({ tabId, text: count > 0 ? String(Math.min(count, 99)) : "" });
  if (count > 0) api.action.setBadgeBackgroundColor({ tabId, color: "#0A84FF" });
  api.action.setBadgeTextColor?.({ tabId, color: "#FFFFFF" });
}

api.runtime.onMessage.addListener((message, sender) => {
  if (message?.type === "count" && sender.tab) badge(sender.tab.id, message.count);
  // A stream seen inside a frame is passed up to the page, which keeps the list.
  if (message?.type === "stream" && sender.tab) {
    const found = { type: "found", url: message.url, referer: sender.url };
    Promise.resolve(api.tabs.sendMessage(sender.tab.id, found, { frameId: 0 })).catch(() => {});
  }
});

// Sites that change page without reloading keep the same content script, so ask it to count again.
api.tabs.onUpdated.addListener((tabId, change) => {
  if (change.status === "loading" || change.url) {
    badge(tabId, 0);
    Promise.resolve(api.tabs.sendMessage(tabId, { type: "recount" })).catch(() => {});
  }
});

api.runtime.onInstalled.addListener(() => {
  api.contextMenus.create({ id: "seal", title: "Download with Seal", contexts: ["page", "link", "video", "audio"] });
  hello();
});
api.runtime.onStartup.addListener(hello);

// The context menu opens Seal's own panel, which asks before downloading.
api.contextMenus.onClicked.addListener((info) => {
  const url = info.linkUrl || info.srcUrl || info.pageUrl;
  if (/^https?:\/\//i.test(url || "")) {
    api.tabs.create({ url: "seal://download?url=" + encodeURIComponent(url) });
  }
});
