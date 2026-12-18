import Foundation

public struct Tools: Sendable, Equatable {
    public var ytdlp: URL?
    public var ffmpeg: URL?
    public var aria2c: URL?
    public let searchPath: [String]

    public static let standardPath = [
        "/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin",
        NSHomeDirectory() + "/.local/bin", NSHomeDirectory() + "/.deno/bin",
    ]

    /// yt-dlp is taken from the custom path, then the copy Seal manages, then the system.
    /// ffmpeg is taken from the system, then the copy Seal installed.
    public static func locate(customYtdlp: String = "", managed: URL? = nil, managedFFmpeg: URL? = nil,
                              searchPath: [String] = standardPath) -> Tools {
        func find(_ name: String) -> URL? {
            searchPath.map { URL(filePath: $0).appending(path: name) }
                .first { FileManager.default.isExecutableFile(atPath: $0.path) }
        }
        var ytdlp = find("yt-dlp")
        if let managed, FileManager.default.isExecutableFile(atPath: managed.path) { ytdlp = managed }
        if !customYtdlp.isEmpty, FileManager.default.isExecutableFile(atPath: customYtdlp) {
            ytdlp = URL(filePath: customYtdlp)
        }
        var ffmpeg = find("ffmpeg")
        if ffmpeg == nil, let managedFFmpeg, FileManager.default.isExecutableFile(atPath: managedFFmpeg.path) {
            ffmpeg = managedFFmpeg
        }
        return Tools(ytdlp: ytdlp, ffmpeg: ffmpeg, aria2c: find("aria2c"), searchPath: searchPath)
    }
}

public struct EngineError: LocalizedError, Sendable {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var out: [String] = []
    private var err: [String] = []
    func add(_ line: String, _ isError: Bool) { lock.withLock { if isError { err.append(line) } else { out.append(line) } } }
    var output: String { lock.withLock { out.joined(separator: "\n") } }
    var errors: [String] { lock.withLock { err } }
}

public enum Engine {
    public static func fetchInfo(url: String, options: DownloadOptions, playlist: Bool = true,
                                 tools: Tools, stream: MediaStream? = nil) async throws -> MediaInfo {
        guard let ytdlp = tools.ytdlp else { throw EngineError("yt-dlp is not installed.") }
        let lines = Lines()
        var arguments = Arguments.info(url: url, options: options, playlist: playlist)
        if let stream { arguments = stream.redirect(arguments) }
        let process = ToolProcess(executable: ytdlp, arguments: arguments,
                                  searchPath: tools.searchPath)
        let status = try await process.run { lines.add($0, $1) }
        try Task.checkCancellation()
        guard status == 0 else {
            throw EngineError(lines.errors.last { $0.hasPrefix("ERROR:") } ?? lines.errors.last ?? "yt-dlp failed (\(status)).")
        }
        return try JSONDecoder().decode(MediaInfo.self, from: Data(lines.output.utf8))
    }
}
