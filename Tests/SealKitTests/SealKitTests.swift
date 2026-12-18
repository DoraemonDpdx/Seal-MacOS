import CryptoKit
import Foundation
import Testing
@testable import SealKit

@Test func urlComesAfterTheOptionTerminator() {
    let a = Arguments.download(url: "--exec=boom", options: DownloadOptions())
    #expect(a.suffix(2) == ["--", "--exec=boom"])
}

@Test func compatibilitySorterPutsCodecBeforeResolution() {
    var o = DownloadOptions()
    o.resolution = .p1080
    #expect(Arguments.formatSorter(o) == "proto,vcodec:h264,ext,res:1080")
    o.videoPreset = .quality
    #expect(Arguments.formatSorter(o) == "res:1080,vcodec:av01")
}

@Test func audioDownloadExtractsAndUsesAudioFolder() {
    var o = DownloadOptions()
    o.audioOnly = true
    o.audioFormat = .mp3
    o.audioDirectory = "/a"
    o.videoDirectory = "/v"
    let a = Arguments.download(url: "https://x.test/1", options: o)
    #expect(a.contains("-x"))
    #expect(a.contains("mp3"))
    #expect(a.contains("/a"))
    #expect(!a.contains("/v"))
    #expect(!a.contains("--merge-output-format"))
}

@Test func playlistEntryAndSubfolders() {
    var o = DownloadOptions()
    o.subfolderPerPlaylist = true
    o.subfolderPerSite = true
    let a = Arguments.download(url: "https://x.test/p", options: o, playlistIndex: 3)
    #expect(a.contains("--playlist-items"))
    #expect(a.contains("%(extractor_key)s/%(playlist)s/%(title).200B.%(ext)s"))
}

@Test func customTitleCannotEscapeTheFolderOrExpandFields() {
    var o = DownloadOptions()
    o.title = "../50% %(id)s"
    let a = Arguments.download(url: "https://x.test/1", options: o)
    #expect(a.contains("..-50%% %%(id)s.%(ext)s"))
}

@Test func progressAndFileLines() {
    #expect(OutputLine("SEALPROGRESS| 42.5%| 1.20MiB/s|00:12") == .progress(fraction: 0.425, speed: "1.20MiB/s", eta: "00:12"))
    #expect(OutputLine("SEALFILE|/tmp/a b.mp4") == .file("/tmp/a b.mp4"))
    #expect(OutputLine("ERROR: nope") == .error("nope"))
}

@Test func linksAreExtractedFromPastedText() {
    #expect(Links.extract(from: "see https://a.test/x\nfile:///etc https://a.test/x http://b.test") ==
            ["https://a.test/x", "http://b.test"])
}

@Test func olderSettingsStillDecode() {
    let o = DownloadOptions.decode(Data(#"{"audioOnly":true}"#.utf8))
    #expect(o?.audioOnly == true)
    #expect(o?.concurrentFragments == 4)
}

@Test func sitesAreRecognisedByHost() {
    #expect(SourceSite(link: "https://www.instagram.com/p/a") == .instagram)
    #expect(SourceSite(link: "https://youtu.be/a") == .youtube)
    #expect(SourceSite(link: "https://in.pinterest.com/pin/1") == .pinterest)
    #expect(SourceSite(link: "https://notyoutube.com/a") == .other)
}

@Test func cookiesUseTheNetscapeLayout() {
    let cookie = HTTPCookie(properties: [.domain: ".a.test", .path: "/", .name: "n", .value: "v"])!
    let text = NetscapeCookies.text([cookie])
    #expect(text.contains(".a.test\tTRUE\t/\tFALSE\t0\tn\tv\n"))
    #expect(NetscapeCookies.looksValid(text))
    #expect(!NetscapeCookies.looksValid("hello"))
}

@Test func customFolderWinsAndIncognitoSkipsTheCache() {
    var o = DownloadOptions()
    o.videoDirectory = "/v"
    o.customDirectory = "/c"
    o.incognito = true
    let a = Arguments.download(url: "https://x.test/1", options: o)
    #expect(a.contains("/c") && !a.contains("/v"))
    #expect(a.contains("--no-cache-dir"))
}

@Test func bundledYtdlpReplacesOnlyOlderCopies() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "seal-seed-\(UUID().uuidString)")
    let resources = root.appending(path: "res")
    try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
    func ship(_ version: String) throws {
        try version.write(to: resources.appending(path: "yt-dlp"), atomically: true, encoding: .utf8)
        try version.write(to: resources.appending(path: "yt-dlp.version"), atomically: true, encoding: .utf8)
    }
    let managed = ManagedYtdlp(folder: root.appending(path: "bin"))
    for (shipped, expected) in [("2026.01.02", "2026.01.02"), ("2026.01.01", "2026.01.02"), ("2026.02.01", "2026.02.01")] {
        try ship(shipped)
        try managed.seed(from: resources)
        #expect(try String(contentsOf: managed.binary, encoding: .utf8) == expected)
    }
    try FileManager.default.removeItem(at: root)
}

@Test func browserRequestsOnlyCarrySafeChoices() throws {
    let json = #"{"type":"download","url":"https://youtu.be/abc","audioOnly":true,"resolution":720,"proxy":"x"}"#
    let request = try JSONDecoder().decode(BrowserRequest.self, from: Data(json.utf8))
    let options = request.apply(to: DownloadOptions())
    #expect(request.link == "https://youtu.be/abc")
    #expect(options.audioOnly && options.resolution == .p720 && options.proxy.isEmpty)
    #expect(BrowserRequest(type: "download", url: "--exec rm").link == nil)
    #expect(BrowserRequest(type: "download", url: "file:///etc/passwd").link == nil)
}

@Test func onlySealsExtensionMayStartTheBridge() throws {
    let chrome = try #require(Browser.all.first { $0.id == "com.google.Chrome" })
    let text = String(decoding: try chrome.hostManifest(bridge: "/x/SealBridge"), as: UTF8.self)
    #expect(text.contains(Browser.chromiumExtensionID))
    #expect(!text.contains("*"))
    #expect(BrowserRequest.frame(Data("{}".utf8)) == Data([2, 0, 0, 0, 123, 125]))
}

@Test func ffmpegInstallsOnlyWhatMatchesItsChecksum() async throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: "seal-test-\(UUID().uuidString)")
    try files.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: root) }
    let source = root.appending(path: "ffmpeg"), zip = root.appending(path: "ffmpeg.zip")
    try "tool".write(to: source, atomically: true, encoding: .utf8)
    let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-c", "-k", source.path, zip.path])
    ditto.waitUntilExit()
    let digest = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
    let installer = FFmpegInstaller(folder: root.appending(path: "bin"))

    await #expect(throws: EngineError.self) {
        try await installer.install([.init(name: "ffmpeg", url: zip, sha256: String(repeating: "0", count: 64))])
    }
    #expect(!files.fileExists(atPath: installer.binary.path))

    try await installer.install([.init(name: "ffmpeg", url: zip, sha256: digest)])
    #expect(files.isExecutableFile(atPath: installer.binary.path))
    let tools = Tools.locate(managedFFmpeg: installer.binary, searchPath: [])
    #expect(tools.ffmpeg == installer.binary)
}

/// Downloads the real pinned builds, so it only runs when `SEAL_E2E_FFMPEG` names a folder to install into.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SEAL_E2E_FFMPEG"] != nil))
func installsThePublishedFFmpeg() async throws {
    let folder = URL(filePath: ProcessInfo.processInfo.environment["SEAL_E2E_FFMPEG"]!)
    try await FFmpegInstaller(folder: folder).install()
    for package in FFmpegInstaller.packages {
        let tool = ToolProcess(executable: folder.appending(path: package.name), arguments: ["-version"], searchPath: [])
        let status = try await tool.run(onLine: { _, _ in })
        #expect(status == 0)
    }
}

@Test func picksThePlaylistOverSegmentsAndFiles() {
    let found = ["https://a.test/clip.mp4", "https://a.test/s/seg1.ts", "https://a.test/s/720.m3u8",
                 "https://a.test/s/master.m3u8?token=1"].map { MediaStream(url: $0, referer: "https://a.test:8443/watch") }
    let best = MediaStream.best(found)
    #expect(best?.url == "https://a.test/s/master.m3u8?token=1")
    #expect(MediaStream.best([found[1]]) == nil)
    let arguments = best?.redirect(["-o", "x", "--", "https://a.test/page"]) ?? []
    #expect(arguments.suffix(2) == ["--", best!.url])
    #expect(arguments.contains("Origin:https://a.test:8443"))
}

/// Loads a real page in WebKit, so it only runs when `SEAL_E2E_STREAM_PAGE` names one with a stream on it.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["SEAL_E2E_STREAM_PAGE"] != nil))
func findsAStreamAPageLoadsByItself() async throws {
    let page = URL(string: ProcessInfo.processInfo.environment["SEAL_E2E_STREAM_PAGE"]!)!
    let stream = try #require(await PageSniffer.find(on: page, privately: true))
    print("FOUND \(stream.url) | referer \(stream.referer) | title \(stream.title)")
    let arguments = stream.redirect(Arguments.download(url: page.absoluteString, options: {
        var options = DownloadOptions()
        options.videoDirectory = ProcessInfo.processInfo.environment["SEAL_E2E_STREAM_OUT"]!
        options.title = stream.title
        return options
    }()))
    let tools = Tools.locate(searchPath: Tools.standardPath)
    let ytdlp = URL(filePath: ProcessInfo.processInfo.environment["SEAL_E2E_YTDLP"]!)
    let process = ToolProcess(executable: ytdlp, arguments: arguments, searchPath: tools.searchPath)
    let status = try await process.run { line, isError in if isError { print(line) } }
    #expect(status == 0)
}

@Test func takesAStreamFromTheBrowserOnlyWithItsPage() throws {
    let body = #"{"type":"download","url":"https://a.test/v/master.m3u8","referer":"https://a.test/watch","title":"Clip"}"#
    let request = try JSONDecoder().decode(BrowserRequest.self, from: Data(body.utf8))
    #expect(request.stream?.referer == "https://a.test/watch")
    #expect(request.stream?.title == "Clip")
    #expect(MediaStream.sent(url: "https://a.test/page.html", referer: "https://a.test/", title: nil) == nil)
    #expect(MediaStream.sent(url: "https://a.test/a.m3u8", referer: "file:///etc/hosts", title: nil) == nil)
    #expect(MediaStream.sent(url: "https://a.test/a.m3u8", referer: nil, title: nil) == nil)
}
