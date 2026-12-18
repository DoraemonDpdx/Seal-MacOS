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
