import Foundation

/// The website a download came from, used to filter the history.
public enum SourceSite: String, CaseIterable, Sendable {
    case youtube = "YouTube", instagram = "Instagram", tiktok = "TikTok", pinterest = "Pinterest"
    case facebook = "Facebook", x = "X", reddit = "Reddit", soundcloud = "SoundCloud"
    case vimeo = "Vimeo", twitch = "Twitch", other = "Other"

    private var domains: [String] {
        switch self {
        case .youtube: ["youtube.com", "youtu.be", "youtube-nocookie.com"]
        case .instagram: ["instagram.com"]
        case .tiktok: ["tiktok.com"]
        case .pinterest: ["pinterest.com", "pin.it", "pinterest.co.uk", "pinterest.in"]
        case .facebook: ["facebook.com", "fb.watch", "fb.com"]
        case .x: ["x.com", "twitter.com"]
        case .reddit: ["reddit.com", "redd.it"]
        case .soundcloud: ["soundcloud.com"]
        case .vimeo: ["vimeo.com"]
        case .twitch: ["twitch.tv"]
        case .other: []
        }
    }

    public init(link: String) {
        let host = URL(string: link)?.host()?.lowercased() ?? ""
        self = Self.allCases.first { site in
            site.domains.contains { host == $0 || host.hasSuffix("." + $0) }
        } ?? .other
    }
}

/// The Netscape cookies.txt format yt-dlp reads.
public enum NetscapeCookies {
    public static func text(_ cookies: [HTTPCookie]) -> String {
        let lines = cookies.map { cookie in
            [(cookie.isHTTPOnly ? "#HttpOnly_" : "") + cookie.domain,
             cookie.domain.hasPrefix(".") ? "TRUE" : "FALSE",
             cookie.path,
             cookie.isSecure ? "TRUE" : "FALSE",
             String(Int(cookie.expiresDate?.timeIntervalSince1970 ?? 0)),
             cookie.name, cookie.value].joined(separator: "\t")
        }
        return "# Netscape HTTP Cookie File\n" + lines.map { $0 + "\n" }.joined()
    }

    public static func looksValid(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).contains { $0.split(separator: "\t", omittingEmptySubsequences: false).count == 7 }
    }
}

/// Seal's own copy of yt-dlp. The app bundle is signed and must not change, so the bundled binary is
/// copied out to where it can update itself.
public struct ManagedYtdlp: Sendable {
    public let folder: URL
    public var binary: URL { folder.appending(path: "yt-dlp") }
    private var stamp: URL { folder.appending(path: "yt-dlp.version") }

    public init(folder: URL) { self.folder = folder }

    public var version: String { Self.read(stamp) }

    public func record(version: String) {
        try? version.write(to: stamp, atomically: true, encoding: .utf8)
    }

    /// Copies the bundled binary in when there is none, or when the app ships a newer one.
    public func seed(from resources: URL) throws {
        let source = resources.appending(path: "yt-dlp")
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let shipped = Self.read(resources.appending(path: "yt-dlp.version"))
        if FileManager.default.fileExists(atPath: binary.path),
           shipped.compare(version, options: .numeric) != .orderedDescending { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appending(path: "yt-dlp.new")
        try? FileManager.default.removeItem(at: temporary)
        try FileManager.default.copyItem(at: source, to: temporary)
        _ = try FileManager.default.replaceItemAt(binary, withItemAt: temporary)
        record(version: shipped)
    }

    private static func read(_ url: URL) -> String {
        ((try? String(contentsOf: url, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
