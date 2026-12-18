import CryptoKit
import Foundation

/// A release of Seal published on GitHub.
public struct SealRelease: Sendable, Equatable {
    public static let repository = URL(string: "https://github.com/DoraemonDpdx/Seal-MacOS")!
    static let api = URL(string: "https://api.github.com/repos/DoraemonDpdx/Seal-MacOS/releases/latest")!

    public let version: String
    public let page: URL
    public let download: URL
    public let sha256: String

    /// Reads GitHub's answer. A release counts only if it has a disk image with a checksum, from this repository.
    public static func parse(_ data: Data) throws -> SealRelease {
        struct Answer: Decodable {
            struct Asset: Decodable {
                let name: String
                let digest: String?
                let browser_download_url: URL
            }
            let tag_name: String
            let html_url: URL
            let assets: [Asset]
        }
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        let prefix = repository.absoluteString + "/releases/download/"
        guard let asset = answer.assets.first(where: { $0.name.hasSuffix(".dmg") }),
              asset.browser_download_url.absoluteString.hasPrefix(prefix),
              let digest = asset.digest, digest.hasPrefix("sha256:")
        else { throw EngineError("The latest release has no download Seal can check.") }
        let version = answer.tag_name.drop { !$0.isNumber }
        return SealRelease(version: String(version), page: answer.html_url,
                           download: asset.browser_download_url, sha256: String(digest.dropFirst(7)))
    }

    public static func latest() async throws -> SealRelease {
        var request = URLRequest(url: api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard status == 200 else { throw EngineError("GitHub didn't answer (\(status)). Try again later.") }
        return try parse(data)
    }

    public func isNewer(than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    /// Downloads this release, checks it, and puts it where `app` is. The old copy stays if anything fails.
    public func install(over app: URL) async throws {
        let files = FileManager.default
        let (downloaded, response) = try await URLSession.shared.download(from: download)
        defer { try? files.removeItem(at: downloaded) }
        guard (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else {
            throw EngineError("The update couldn't be downloaded.")
        }
        let digest = SHA256.hash(data: try Data(contentsOf: downloaded, options: .mappedIfSafe))
        guard digest.map({ String(format: "%02x", $0) }).joined() == sha256 else {
            throw EngineError("The download didn't match its checksum, so it was discarded.")
        }

        // A staging folder on the same disk as the app, so the swap is a single step.
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                    appropriateFor: app, create: true)
        defer { try? files.removeItem(at: staging) }
        let volume = staging.appending(path: "volume")
        try files.createDirectory(at: volume, withIntermediateDirectories: true)
        try await Self.run("/usr/bin/hdiutil",
                           ["attach", "-nobrowse", "-readonly", "-mountpoint", volume.path, downloaded.path],
                           failure: "Couldn't open the update.")
        let copy = staging.appending(path: "Seal.app")
        do {
            try await Self.run("/usr/bin/ditto", [volume.appending(path: "Seal.app").path, copy.path],
                               failure: "Couldn't copy the update.")
        } catch {
            try? await Self.run("/usr/bin/hdiutil", ["detach", volume.path, "-force"], failure: "")
            throw error
        }
        try? await Self.run("/usr/bin/hdiutil", ["detach", volume.path, "-force"], failure: "")

        let info = NSDictionary(contentsOf: copy.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == "com.doraemondpdx.seal-macos",
              info?["CFBundleShortVersionString"] as? String == version
        else { throw EngineError("The download isn't the Seal version it says it is.") }
        try await Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", copy.path],
                           failure: "The update is damaged.")
        _ = try files.replaceItemAt(app, withItemAt: copy)
    }

    private static func run(_ tool: String, _ arguments: [String], failure: String) async throws {
        let process = ToolProcess(executable: URL(filePath: tool), arguments: arguments, searchPath: [])
        guard try await process.run(onLine: { _, _ in }) == 0 else { throw EngineError(failure) }
    }
}
