import Foundation
import Testing
@testable import SealKit

private final class Output: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [OutputLine] = []
    func add(_ line: String) { lock.withLock { lines.append(OutputLine(line)) } }
    var all: [OutputLine] { lock.withLock { lines } }
}

private let page = ProcessInfo.processInfo.environment["SEAL_E2E_URL"]

/// Runs the real yt-dlp and ffmpeg against a local web page; see README.
@Suite(.enabled(if: page != nil), .serialized)
struct EndToEndTests {
    let tools = Tools.locate()

    private func download(_ options: DownloadOptions) async throws -> (Int32, [OutputLine]) {
        let output = Output()
        let process = ToolProcess(executable: tools.ytdlp!,
                                  arguments: Arguments.download(url: page!, options: options),
                                  searchPath: tools.searchPath)
        let status = try await process.run { line, _ in output.add(line) }
        return (status, output.all)
    }

    private func options() -> DownloadOptions {
        var o = DownloadOptions()
        let folder = FileManager.default.temporaryDirectory.appending(path: "seal-e2e-\(UUID().uuidString)").path
        o.videoDirectory = folder
        o.audioDirectory = folder
        return o
    }

    @Test func lookupVideoAndAudio() async throws {
        let info = try await Engine.fetchInfo(url: page!, options: DownloadOptions(), tools: tools)
        #expect(!info.displayTitle.isEmpty)

        var audio = options()
        audio.audioOnly = true
        audio.audioFormat = .mp3
        audio.cropArtwork = true
        for o in [options(), audio] {
            let (status, lines) = try await download(o)
            #expect(status == 0, "\(lines)")
            let files = lines.compactMap { if case .file(let path) = $0 { path } else { nil } }
            #expect(files.count == 1)
            #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0) })
            #expect(lines.contains { if case .progress = $0 { true } else { false } })
            print("E2E file:", files)
            try? FileManager.default.removeItem(atPath: o.videoDirectory)
        }
    }

    @Test func cancellingStopsTheDownload() async throws {
        var o = options()
        o.rateLimitKB = 5
        let process = ToolProcess(executable: tools.ytdlp!,
                                  arguments: Arguments.download(url: page!, options: o),
                                  searchPath: tools.searchPath)
        let run = Task { try await process.run { _, _ in } }
        try await Task.sleep(for: .seconds(3))
        let start = ContinuousClock.now
        process.cancel()
        let status = try await run.value
        #expect(status != 0)
        #expect(process.wasCancelled)
        #expect(ContinuousClock.now - start < .seconds(5))
        try? FileManager.default.removeItem(atPath: o.videoDirectory)
    }
}
