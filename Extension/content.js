// Counts the videos on the page for the toolbar badge, and lists them for the popup.
(() => {
  const api = globalThis.browser ?? globalThis.chrome;

  // Streaming playlists this frame has loaded. A player embedded from another site runs in its own frame.
  const playlist = (value) => /^https?:\/\/[^?#]+\.(m3u8|mpd)([?#]|$)/i.test(value || "");
  const streams = new Map();
  let changed = () => {};
  function add(url, referer) {
    if (!playlist(url) || streams.has(url) || streams.size >= 50) return;
    streams.set(url, referer);
    changed();
  }
  function note(url) {
    if (!playlist(url)) return;
    if (window === window.top) add(url, location.href);
    else try { api.runtime.sendMessage({ type: "stream", url }); } catch { /* the extension was reloaded */ }
  }
  try {
    new PerformanceObserver((list) => list.getEntries().forEach((e) => note(e.name)))
      .observe({ type: "resource", buffered: true });
  } catch { /* not supported */ }
  // Safari plays HLS itself, so the playlist is the video's own address.
  document.addEventListener("loadedmetadata", (event) => note(event.target.currentSrc), true);
  if (window !== window.top) return;

  // Pages that are a video even before a player element shows up.
  const watchPages = [
    /youtube\.com\/(watch|shorts\/|live\/)/, /youtu\.be\/./, /instagram\.com\/(reel|reels|p|tv)\//,
    /tiktok\.com\/@[^/]+\/video\//, /vimeo\.com\/\d+/, /(x|twitter)\.com\/[^/]+\/status\//,
    /facebook\.com\/(watch|reel|[^/]+\/videos\/)/, /pinterest\.[a-z.]+\/pin\//, /reddit\.com\/r\/[^/]+\/comments\//,
    /twitch\.tv\/videos\//,
  ];
  const needsPlayer = /(x|twitter)\.com|reddit\.com|pinterest\.|instagram\.com\/p\//;

  const web = (value) => /^https?:\/\//i.test(value || "");
  const meta = (name) => document.querySelector(`meta[property="${name}"], meta[name="${name}"]`)?.content;

  function scan() {
    const players = [...document.querySelectorAll("video")].filter((v) => {
      const box = v.getBoundingClientRect();
      return v.currentSrc || v.src || v.querySelector("source") || box.width > 120;
    });
    const embeds = document.querySelectorAll(
      'iframe[src*="youtube.com/embed"], iframe[src*="youtube-nocookie.com/embed"], iframe[src*="player.vimeo.com"]');
    const watching = watchPages.some((p) => p.test(location.href))
      && (!needsPlayer.test(location.href) || players.length > 0);

    const items = [];
    const seen = new Set();
    const add = (url, label, referer) => {
      if (web(url) && !seen.has(url)) { seen.add(url); items.push({ url, label, referer }); }
    };
    const title = meta("og:title") || document.title || location.hostname;
    if (!watching) {
      // The master playlist lists every quality, so when there is one the others are only noise.
      const found = [...streams];
      const masters = found.filter(([url]) => /master|variant/i.test(url.split(/[?#]/)[0].split("/").pop()));
      (masters.length ? masters : found).slice(0, 5).forEach(([url, referer], i) =>
        add(url, `Stream ${i + 1} (${/\.mpd([?#]|$)/i.test(url) ? "DASH" : "M3U8"})`, referer));
      embeds.forEach((frame, i) => add(frame.src, `Embedded video ${i + 1}`));
      players.forEach((v, i) => {
        const source = v.currentSrc || v.src || v.querySelector("source")?.src;
        if (!playlist(source)) add(source, `Video file ${i + 1}`);
      });
    }
    // A video's own page is the best link for it. So is the page when its players only have private
    // addresses that nothing outside the browser can fetch.
    if (watching || (!items.length && (players.length || meta("og:video")))) add(location.href, title);
    return { count: items.length, title, items, thumbnail: meta("og:image") || players.find((v) => web(v.poster))?.poster || "" };
  }

  let last = -1;
  let timer = null;
  function report() {
    timer = null;
    const { count } = scan();
    if (count === last) return;
    last = count;
    try { api.runtime.sendMessage({ type: "count", count }); } catch { /* the extension was reloaded */ }
  }
  const schedule = () => { timer ??= setTimeout(report, 600); };

  api.runtime.onMessage.addListener((message, _sender, reply) => {
    if (message?.type === "scan") reply(scan());
    if (message?.type === "recount") { last = -1; schedule(); }
    // A move to another page without a reload leaves the last page's streams behind.
    if (message?.type === "recount") streams.clear();
    if (message?.type === "found") add(message.url, message.referer);
  });
  changed = schedule;
  new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
  document.addEventListener("loadedmetadata", schedule, true);
  schedule();
})();
