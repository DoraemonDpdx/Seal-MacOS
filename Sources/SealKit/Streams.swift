import AppKit
import WebKit

/// A video stream found by loading a page, with what the server expects to be told when it is fetched.
public struct MediaStream: Sendable, Equatable {
    public var url: String
    /// The page, or the frame inside it, that asked for the stream.
    public var referer: String
    public var title: String
    public var userAgent: String

    public init(url: String, referer: String, title: String = "", userAgent: String = PageSniffer.userAgent) {
        (self.url, self.referer, self.title, self.userAgent) = (url, referer, title, userAgent)
    }

    /// A stream handed over by a browser extension, with the page or frame that was playing it.
    /// Returns nil for anything but a web stream with a web page behind it.
    public static func sent(url: String, referer: String?, title: String?) -> MediaStream? {
        guard rank(url) != nil, let referer, Links.extract(from: referer) == [referer] else { return nil }
        return MediaStream(url: url, referer: referer, title: String((title ?? "").prefix(120)))
    }

    /// HLS and DASH playlists are what players load; a plain file is the fallback. Segments are neither.
    static func rank(_ link: String) -> Int? {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme) else { return nil }
        switch url.pathExtension.lowercased() {
        case "m3u8": return url.lastPathComponent.lowercased().contains("master") ? 0 : 1
        case "mpd": return 2
        case "mp4", "webm", "m4v", "mov": return 3
        default: return nil
        }
    }

    /// The best of what a page asked for. A player loads the master playlist first, so ties go to the earliest.
    public static func best(_ found: [MediaStream]) -> MediaStream? {
        found.enumerated()
            .compactMap { index, stream in rank(stream.url).map { ($0, index, stream) } }
            .min { ($0.0, $0.1) < ($1.0, $1.1) }?.2
    }

    var headerArguments: [String] {
        var a = ["--user-agent", userAgent]
        if let page = URL(string: referer), let scheme = page.scheme, let host = page.host() {
            let port = page.port.map { ":\($0)" } ?? ""
            a += ["--referer", referer, "--add-headers", "Origin:\(scheme)://\(host)\(port)"]
        }
        return a
    }

    /// Points arguments built for a page, which end in `-- <link>`, at the stream instead.
    public func redirect(_ arguments: [String]) -> [String] {
        Array(arguments.dropLast(2)) + headerArguments + ["--", url]
    }
}

/// Opens a page out of sight, starts its player muted and notes which video streams it asks for.
/// Protected (DRM) video is left alone.
@MainActor
public final class PageSniffer: NSObject, WKScriptMessageHandler {
    public nonisolated static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    private var found: [MediaStream] = []

    public static func find(on page: URL, privately: Bool = false, timeout: Duration = .seconds(25)) async -> MediaStream? {
        guard ["http", "https"].contains(page.scheme) else { return nil }
        return await PageSniffer().run(page, privately: privately, timeout: timeout)
    }

    private func run(_ page: URL, privately: Bool, timeout: Duration) async -> MediaStream? {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = privately ? .nonPersistent() : .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        configuration.userContentController.add(self, name: "seal")

        let frame = NSRect(x: -20000, y: -20000, width: 1280, height: 720)
        let web = WKWebView(frame: NSRect(origin: .zero, size: frame.size), configuration: configuration)
        web.customUserAgent = Self.userAgent
        // A web view that is in no window is throttled and many players never start in it.
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.transient, .ignoresCycle]
        window.contentView = web
        window.orderBack(nil)
        defer {
            web.stopLoading()
            web.loadHTMLString("", baseURL: nil)
            configuration.userContentController.removeScriptMessageHandler(forName: "seal")
            window.close()
        }
        web.load(URLRequest(url: page))

        let clock = ContinuousClock()
        var deadline = clock.now + timeout
        var settling = false
        while clock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return nil }
            // Once something turns up, give the player a moment to ask for anything better.
            if !settling, !found.isEmpty {
                settling = true
                deadline = min(deadline, clock.now + .seconds(2))
            }
        }
        guard var best = MediaStream.best(found) else { return nil }
        best.title = String((web.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        return best
    }

    public func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard found.count < 200, let body = message.body as? [String: String],
              let url = body["url"], let referer = body["referer"], MediaStream.rank(url) != nil,
              !found.contains(where: { $0.url == url }) else { return }
        found.append(MediaStream(url: url, referer: referer))
    }

    /// Runs in every frame, so players embedded from another site are seen too.
    private static let script = """
    (() => {
      const report = (link) => {
        try {
          const url = new URL(link, location.href).href;
          if (/^https?:/.test(url)) window.webkit.messageHandlers.seal.postMessage({ url, referer: location.href });
        } catch {}
      };
      const fetch = window.fetch;
      if (fetch) window.fetch = function (input, init) {
        report(input && input.url ? input.url : String(input));
        return fetch.call(this, input, init);
      };
      const open = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (method, url, ...rest) {
        report(String(url));
        return open.call(this, method, url, ...rest);
      };
      const clicked = new WeakSet();
      setInterval(() => {
        for (const media of document.querySelectorAll('video, audio')) {
          media.muted = true;
          if (media.currentSrc || media.src) report(media.currentSrc || media.src);
          for (const source of media.querySelectorAll('source[src]')) report(source.src);
          if (media.paused) media.play()?.catch(() => {});
        }
        const play = '.vjs-big-play-button, .jw-icon-display, .plyr__control--overlaid, ' +
          'button[aria-label*="play" i], button[class*="play" i]';
        for (const button of document.querySelectorAll(play)) {
          if (!clicked.has(button)) { clicked.add(button); button.click(); }
        }
        for (const entry of performance.getEntriesByType('resource')) report(entry.name);
      }, 500);
    })();
    """
}
