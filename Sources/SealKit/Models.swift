import Foundation

public struct MediaFormat: Decodable, Identifiable, Hashable, Sendable {
    public var formatID: String
    public var ext: String?
    public var vcodec: String?
    public var acodec: String?
    public var height: Double?
    public var fps: Double?
    public var tbr: Double?
    public var fileSize: Double?
    public var fileSizeApprox: Double?
    public var note: String?

    public var id: String { formatID }
    public var hasVideo: Bool { vcodec != "none" && (vcodec != nil || height != nil) }
    public var hasAudio: Bool { acodec != "none" && acodec != nil }
    public var size: Double? { fileSize ?? fileSizeApprox }

    enum CodingKeys: String, CodingKey {
        case formatID = "format_id", ext, vcodec, acodec, height, fps, tbr
        case fileSize = "filesize", fileSizeApprox = "filesize_approx", note = "format_note"
    }
}

public struct MediaInfo: Decodable, Equatable, Sendable {
    public var type: String?
    public var id: String?
    public var title: String?
    public var uploader: String?
    public var channel: String?
    public var thumbnail: String?
    public var thumbnails: [Thumbnail]?
    public var duration: Double?
    public var webpageURL: String?
    public var url: String?
    public var extractorKey: String?
    public var formats: [MediaFormat]?
    public var entries: [MediaInfo?]?
    public var subtitles: [String: [Subtitle]]?

    public struct Subtitle: Decodable, Equatable, Sendable { public var ext: String? }
    public var subtitleLanguages: [String] { (subtitles ?? [:]).keys.filter { $0 != "live_chat" }.sorted() }

    public struct Thumbnail: Decodable, Equatable, Sendable { public var url: String? }

    enum CodingKeys: String, CodingKey {
        case type = "_type", id, title, uploader, channel, thumbnail, thumbnails, duration
        case webpageURL = "webpage_url", url, extractorKey = "extractor_key", formats, entries, subtitles
    }

    public var isPlaylist: Bool { type == "playlist" }
    public var author: String { uploader ?? channel ?? "" }
    public var displayTitle: String { title ?? id ?? "Untitled" }
    public var thumbnailURL: URL? {
        (thumbnail ?? thumbnails?.last?.url).flatMap(URL.init(string:))
    }
}
