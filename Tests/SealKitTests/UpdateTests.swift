import Foundation
import Testing
@testable import SealKit

private func answer(tag: String, url: String, digest: String?) -> Data {
    let digestField = digest.map { "\"\($0)\"" } ?? "null"
    return Data("""
    {"tag_name":"\(tag)","html_url":"https://github.com/DoraemonDpdx/Seal-MacOS/releases/tag/\(tag)",
     "assets":[{"name":"Seal.dmg","digest":\(digestField),"browser_download_url":"\(url)"}]}
    """.utf8)
}

private let good = "https://github.com/DoraemonDpdx/Seal-MacOS/releases/download/macos-v0.3.3/Seal.dmg"

@Test func readsAReleaseAndComparesVersions() throws {
    let release = try SealRelease.parse(answer(tag: "macos-v0.3.3", url: good, digest: "sha256:abc"))
    #expect(release.version == "0.3.3")
    #expect(release.sha256 == "abc")
    #expect(release.isNewer(than: "0.3.2"))
    #expect(!release.isNewer(than: "0.3.3"))
    #expect(!release.isNewer(than: "0.10.0"))
}

@Test func refusesReleasesItCannotCheck() {
    #expect(throws: (any Error).self) { try SealRelease.parse(answer(tag: "v1", url: good, digest: nil)) }
    #expect(throws: (any Error).self) {
        try SealRelease.parse(answer(tag: "v1", url: "https://example.com/Seal.dmg", digest: "sha256:abc"))
    }
}

/// Downloads the real latest release and installs it over a stand-in app in a temporary folder.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SEAL_E2E_UPDATE"] != nil))
func installsTheLatestRelease() async throws {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appending(path: "seal-update-\(UUID().uuidString)")
    let app = folder.appending(path: "Seal.app")
    try files.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
    defer { try? files.removeItem(at: folder) }
    let release = try await SealRelease.latest()
    try await release.install(over: app)
    let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
    #expect(info?["CFBundleShortVersionString"] as? String == release.version)
    #expect(files.isExecutableFile(atPath: app.appending(path: "Contents/MacOS/Seal").path))
}
