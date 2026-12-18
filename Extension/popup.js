const api = globalThis.browser ?? globalThis.chrome;
const HOST = "com.doraemondpdx.seal";
const $ = (id) => document.getElementById(id);
let page = { items: [] };
let selected = 0;
let kind = "video";

const link = () => page.items[selected]?.url;
// A stream is refused by many hosts unless Seal also says which page was playing it.
const details = () => {
  const referer = page.items[selected]?.referer;
  return referer ? { url: link(), referer, title: page.title } : { url: link() };
};
const openSeal = () => api.tabs.create({ url: "seal://download?" + new URLSearchParams(details()).toString().replace(/\+/g, "%20") });

function show() {
  const count = page.items.length;
  $("empty").hidden = count > 0;
  $("main").hidden = count === 0;
  if (!count) return;
  $("found").textContent = count === 1 ? "1 video" : `${count} videos`;
  $("title").textContent = page.title;
  if (/^https?:/.test(page.thumbnail)) { $("thumb").src = page.thumbnail; $("thumb").hidden = false; }
  if (count > 1) {
    $("sources").hidden = false;
    page.items.forEach((item, index) => {
      const row = document.createElement("label");
      const radio = Object.assign(document.createElement("input"), { type: "radio", name: "source", checked: index === 0 });
      radio.addEventListener("change", () => { selected = index; });
      row.append(radio, Object.assign(document.createElement("span"), { textContent: item.label, title: item.url }));
      $("sources").append(row);
    });
  }
}

document.querySelectorAll("[data-kind]").forEach((button) => button.addEventListener("click", () => {
  kind = button.dataset.kind;
  document.querySelector(".segments").classList.toggle("audio", kind === "audio");
  document.querySelectorAll("[data-kind]").forEach((b) => b.setAttribute("aria-checked", String(b === button)));
  $("qualityRow").hidden = kind === "audio";
}));

$("download").addEventListener("click", async () => {
  $("download").disabled = true;
  try {
    const reply = await api.runtime.sendNativeMessage(HOST, {
      type: "download", ...details(), audioOnly: kind === "audio",
      resolution: Number($("resolution").value), subtitles: $("subtitles").checked, playlist: $("playlist").checked,
    });
    if (!reply?.ok) throw new Error(reply?.error || "Seal did not answer.");
    $("status").textContent = reply.opened ? "Choose your options in Seal." : "Sent to Seal. Downloading…";
  } catch {
    // No native connection: hand the link to the app, which asks before downloading.
    openSeal();
    $("status").textContent = "Opening Seal…";
  }
});
$("more").addEventListener("click", openSeal);

(async () => {
  try {
    const [tab] = await api.tabs.query({ active: true, currentWindow: true });
    page = (await api.tabs.sendMessage(tab.id, { type: "scan" })) ?? page;
  } catch { /* browser pages and stores don't run content scripts */ }
  show();
})();
