import CryptoKit
import Foundation

/// Installs ffmpeg for people who don't have it. The build is pinned: Seal only accepts the exact files
/// whose SHA-256 it was built with.
public struct FFmpegInstaller: Sendable {
    public struct Package: Sendable {
        public let name: String
        public let url: URL
        public let sha256: String
        public init(name: String, url: URL, sha256: String) {
            (self.name, self.url, self.sha256) = (name, url, sha256)
        }
    }

    public static let version = "9.1"
    /// Static Apple silicon builds published by Martin Riedl, https://ffmpeg.martin-riedl.de (GPL).
    public static let packages: [Package] = {
        let base = "https://ffmpeg.martin-riedl.de/download/macos/arm64/1795207104_9.1/"
        return [
            Package(name: "ffmpeg", url: URL(string: base + "ffmpeg.zip")!,
                    sha256: "1f66e9a690a7f1c9e60b012379f8869c11818d1797f45b21dbb2f2564ba61ae1"),
            Package(name: "ffprobe", url: URL(string: base + "ffprobe.zip")!,
                    sha256: "6ef2df5f575042923a28537ab37adf936f28bf3e7b85de23a1447ed447ec1dbd"),
        ]
    }()

    let folder: URL
    public init(folder: URL) { self.folder = folder }

    public var binary: URL { folder.appending(path: "ffmpeg") }

    /// Downloads, checks and unpacks every package before putting any of them in place.
    public func install(_ packages: [Package] = Self.packages) async throws {
        let files = FileManager.default
        let staging = files.temporaryDirectory.appending(path: "seal-ffmpeg-\(UUID().uuidString)")
        try files.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: staging) }

        for package in packages {
            let (downloaded, response) = try await URLSession.shared.download(from: package.url)
            defer { try? files.removeItem(at: downloaded) }
            if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
                throw EngineError("The \(package.name) download failed (\(status)).")
            }
            let digest = SHA256.hash(data: try Data(contentsOf: downloaded, options: .mappedIfSafe))
            guard digest.map({ String(format: "%02x", $0) }).joined() == package.sha256 else {
                throw EngineError("The \(package.name) download didn't match its checksum, so it was discarded.")
            }
            let unzip = ToolProcess(executable: URL(filePath: "/usr/bin/ditto"),
                                    arguments: ["-x", "-k", downloaded.path, staging.path], searchPath: [])
            guard try await unzip.run(onLine: { _, _ in }) == 0,
                  files.fileExists(atPath: staging.appending(path: package.name).path)
            else { throw EngineError("Couldn't unpack \(package.name).") }
        }

        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        for package in packages {
            let target = folder.appending(path: package.name)
            try? files.removeItem(at: target)
            try files.moveItem(at: staging.appending(path: package.name), to: target)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
        }
    }
}
