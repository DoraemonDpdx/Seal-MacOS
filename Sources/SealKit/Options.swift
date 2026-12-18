import Foundation

public enum VideoPreset: String, Codable, CaseIterable, Sendable {
    case compatibility, quality, unspecified
}

public enum VideoResolution: Int, Codable, CaseIterable, Sendable {
    case best = 0, p2160 = 2160, p1440 = 1440, p1080 = 1080, p720 = 720, p480 = 480, p360 = 360, smallest = -1
}

public enum AudioFormat: String, Codable, CaseIterable, Sendable {
    case original, mp3, m4a, opus, flac, wav
}

public enum SubtitleFormat: String, Codable, CaseIterable, Sendable {
    case original, srt, vtt, ass, lrc
}

public enum CookieBrowser: String, Codable, CaseIterable, Sendable {
    case none, safari, chrome, firefox, brave, edge
}

/// Everything that decides how a single download runs. Mirrors Seal's `DownloadPreferences`.
public struct DownloadOptions: Codable, Equatable, Sendable {
    public var audioOnly = false
    public var videoPreset = VideoPreset.compatibility
    public var resolution = VideoResolution.best
    public var audioFormat = AudioFormat.original
    public var formatID = ""
    public var sortingFields = ""
    public var mergeToMKV = false

    public var downloadSubtitles = false
    public var embedSubtitles = true
    public var autoSubtitles = false
    public var subtitleLanguages = "en.*"
    public var subtitleFormat = SubtitleFormat.original

    public var embedMetadata = true
    public var embedThumbnail = false
    public var cropArtwork = false
    public var saveThumbnail = false

    public var sponsorBlock = false
    public var sponsorBlockCategories = "default"

    public var videoDirectory = ""
    public var audioDirectory = ""
    public var subfolderPerSite = false
    public var subfolderPerPlaylist = false
    public var outputTemplate = "%(title).200B.%(ext)s"
    public var restrictFilenames = false
    public var useDownloadArchive = false

    public var concurrentFragments = 4
    public var useAria2c = false
    public var rateLimitKB = 0
    public var proxy = ""
    public var forceIPv4 = false
    public var cookieBrowser = CookieBrowser.none
    public var cookieFile = ""
    public var userAgent = ""
    public var verbose = false

    /// Per-download only.
    public var clipStart = ""
    public var clipEnd = ""
    public var splitChapters = false
    public var title = ""
    public var incognito = false
    public var downloadPlaylist = false
    public var customDirectory = ""

    public init() {}

    /// Tolerates settings saved by an older build that had fewer keys.
    public static func decode(_ data: Data) -> DownloadOptions? {
        guard
            let defaults = try? JSONEncoder().encode(DownloadOptions()),
            var merged = try? JSONSerialization.jsonObject(with: defaults) as? [String: Any],
            let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        merged.merge(stored) { _, new in new }
        guard let combined = try? JSONSerialization.data(withJSONObject: merged) else { return nil }
        return try? JSONDecoder().decode(DownloadOptions.self, from: combined)
    }
}
