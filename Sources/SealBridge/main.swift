// The native messaging host. A browser starts it for one message from Seal's extension.
import AppKit
import SealKit

let support = URL.applicationSupportDirectory.appending(path: "Seal")

/// The browser that started us, found by walking up the process tree.
@MainActor func browser() -> Browser? {
    var pid = getppid()
    for _ in 0..<4 where pid > 1 {
        if let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
           let match = Browser.all.first(where: { $0.id == id }) { return match }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0 else { break }
        pid = info.kp_eproc.e_ppid
    }
    return nil
}

func reply(_ object: [String: Any]) {
    guard let body = try? JSONSerialization.data(withJSONObject: object) else { return }
    FileHandle.standardOutput.write(BrowserRequest.frame(body))
}

func read(_ count: Int) -> Data? {
    var data = Data()
    while data.count < count {
        guard let chunk = try? FileHandle.standardInput.read(upToCount: count - data.count), !chunk.isEmpty
        else { return nil }
        data.append(chunk)
    }
    return data
}

guard let header = read(4) else { exit(1) }
let length = header.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
guard length > 0, length <= BrowserRequest.maximumSize, let body = read(length),
      let request = try? JSONDecoder().decode(BrowserRequest.self, from: body)
else { reply(["ok": false, "error": "Bad request"]); exit(1) }

func folder(_ name: String) throws -> URL {
    let url = support.appending(path: name)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                            attributes: [.posixPermissions: 0o700])
    return url
}

do {
    if let browser = browser() {
        try Data().write(to: folder("connected").appending(path: browser.id))
    }
    if request.type == "download" {
        guard request.link != nil else { reply(["ok": false, "error": "Not a web link"]); exit(0) }
        try body.write(to: folder("inbox").appending(path: "\(UUID().uuidString).json"), options: .atomic)
        let open = Process()
        open.executableURL = URL(filePath: "/usr/bin/open")
        open.arguments = ["-g", "-b", "com.doraemondpdx.seal-macos", "seal://inbox"]
        open.standardOutput = FileHandle.nullDevice
        try open.run()
    }
    reply(["ok": true])
} catch {
    reply(["ok": false, "error": error.localizedDescription])
}
