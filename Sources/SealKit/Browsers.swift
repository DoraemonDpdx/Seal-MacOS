import Foundation

public enum BrowserEngine: String, Sendable { case chromium, firefox, safari }

public struct Browser: Identifiable, Hashable, Sendable {
    public let id: String  // bundle identifier
    public let name: String
    public let engine: BrowserEngine
    /// Where it looks for native messaging hosts, under Application Support.
    let data: String

    public static let chromiumExtensionID = "dkpklighbhomchfklncchjdmkpednicm"
    public static let firefoxExtensionID = "seal@doraemondpdx"
    public static let hostName = "com.doraemondpdx.seal"

    public static let all: [Browser] = [
        Browser(id: "com.apple.Safari", name: "Safari", engine: .safari, data: ""),
        Browser(id: "com.google.Chrome", name: "Google Chrome", engine: .chromium, data: "Google/Chrome"),
        Browser(id: "com.google.Chrome.beta", name: "Chrome Beta", engine: .chromium, data: "Google/Chrome Beta"),
        Browser(id: "com.google.Chrome.canary", name: "Chrome Canary", engine: .chromium, data: "Google/Chrome Canary"),
        Browser(id: "org.chromium.Chromium", name: "Chromium", engine: .chromium, data: "Chromium"),
        Browser(id: "com.microsoft.edgemac", name: "Microsoft Edge", engine: .chromium, data: "Microsoft Edge"),
        Browser(id: "com.brave.Browser", name: "Brave", engine: .chromium, data: "BraveSoftware/Brave-Browser"),
        Browser(id: "company.thebrowser.Browser", name: "Arc", engine: .chromium, data: "Arc/User Data"),
        Browser(id: "company.thebrowser.dia", name: "Dia", engine: .chromium, data: "Dia/User Data"),
        Browser(id: "com.vivaldi.Vivaldi", name: "Vivaldi", engine: .chromium, data: "Vivaldi"),
        Browser(id: "com.operasoftware.Opera", name: "Opera", engine: .chromium, data: "com.operasoftware.Opera"),
        Browser(id: "ai.perplexity.comet", name: "Comet", engine: .chromium, data: "Comet"),
        Browser(id: "net.imput.helium", name: "Helium", engine: .chromium, data: "net.imput.helium"),
        Browser(id: "org.mozilla.firefox", name: "Firefox", engine: .firefox, data: "Mozilla"),
        Browser(id: "org.mozilla.firefoxdeveloperedition", name: "Firefox Developer Edition", engine: .firefox, data: "Mozilla"),
        Browser(id: "org.mozilla.nightly", name: "Firefox Nightly", engine: .firefox, data: "Mozilla"),
        Browser(id: "app.zen-browser.zen", name: "Zen", engine: .firefox, data: "Mozilla"),
    ]

    public func hostManifestURL(applicationSupport: URL) -> URL? {
        data.isEmpty ? nil : applicationSupport.appending(path: "\(data)/NativeMessagingHosts/\(Self.hostName).json")
    }

    /// Lets only Seal's own extension start the bridge.
    public func hostManifest(bridge: String) throws -> Data {
        var manifest: [String: Any] = ["name": Self.hostName, "description": "Seal", "path": bridge, "type": "stdio"]
        if engine == .firefox { manifest["allowed_extensions"] = [Self.firefoxExtensionID] }
        else { manifest["allowed_origins"] = ["chrome-extension://\(Self.chromiumExtensionID)/"] }
        return try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    }
}

/// What an extension may ask for. Only these choices cross over from the browser; never yt-dlp options.
public struct BrowserRequest: Codable, Equatable, Sendable {
    public var type: String
    public var url: String?
    /// For a stream: the page or frame playing it, and what to call the file.
    public var referer: String?
    public var title: String?
    public var audioOnly: Bool?
    public var resolution: Int?
    public var subtitles: Bool?
    public var playlist: Bool?

    public static let maximumSize = 64 * 1024

    public var link: String? {
        guard let url, Links.extract(from: url) == [url] else { return nil }
        return url
    }

    public var stream: MediaStream? { link.flatMap { MediaStream.sent(url: $0, referer: referer, title: title) } }

    public func apply(to options: DownloadOptions) -> DownloadOptions {
        var o = options
        o.audioOnly = audioOnly ?? o.audioOnly
        o.resolution = resolution.flatMap(VideoResolution.init(rawValue:)) ?? o.resolution
        o.downloadSubtitles = subtitles ?? o.downloadSubtitles
        o.downloadPlaylist = playlist ?? false
        return o
    }

    /// Native messaging frames each JSON message with its length.
    public static func frame(_ body: Data) -> Data {
        var length = UInt32(body.count).littleEndian
        return Data(bytes: &length, count: 4) + body
    }
}
