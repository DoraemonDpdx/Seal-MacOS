import Foundation

/// A running command-line tool whose output is delivered line by line.
public final class ToolProcess: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var cancelled = false

    public init(executable: URL, arguments: [String], searchPath: [String]) {
        process.executableURL = executable
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = (searchPath + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        environment["PYTHONIOENCODING"] = "utf-8"
        environment["PYTHONUNBUFFERED"] = "1"
        process.environment = environment
    }

    public var wasCancelled: Bool { lock.withLock { cancelled } }

    /// Runs to completion and returns the exit status. Lines from both pipes are handed to `onLine`.
    public func run(onLine: @escaping @Sendable (String, _ isError: Bool) -> Void) async throws -> Int32 {
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        // waitUntilExit can miss the exit on a background queue and hang, so the exit is awaited through
        // the termination handler, which has to be in place before the launch.
        let group = DispatchGroup()
        group.enter()
        process.terminationHandler = { _ in group.leave() }

        try lock.withLock {
            if cancelled { throw CancellationError() }
            try process.run()
        }

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                for (pipe, isError) in [(out, false), (err, true)] {
                    DispatchQueue.global().async(group: group) {
                        Self.readLines(pipe.fileHandleForReading) { onLine($0, isError) }
                    }
                }
                group.notify(queue: .global()) {
                    continuation.resume(returning: self.process.terminationStatus)
                }
            }
        } onCancel: {
            self.cancel()
        }
    }

    public func cancel() {
        lock.withLock {
            cancelled = true
            guard process.isRunning else { return }
            // yt-dlp starts ffmpeg/aria2c as children, which would otherwise keep running.
            for child in Self.descendants(of: process.processIdentifier) { kill(child, SIGTERM) }
            process.terminate()
        }
    }

    private static func descendants(of pid: pid_t) -> [pid_t] {
        let pgrep = Process()
        let pipe = Pipe()
        pgrep.executableURL = URL(filePath: "/usr/bin/pgrep")
        pgrep.arguments = ["-P", String(pid)]
        pgrep.standardOutput = pipe
        guard (try? pgrep.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let children = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { pid_t($0) }
        return children + children.flatMap { descendants(of: $0) }
    }

    private static func readLines(_ handle: FileHandle, _ emit: (String) -> Void) {
        var buffer = Data()
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            var start = buffer.startIndex
            while let end = buffer[start...].firstIndex(where: { $0 == 10 || $0 == 13 }) {
                if end > start { emit(String(decoding: buffer[start..<end], as: UTF8.self)) }
                start = buffer.index(after: end)
            }
            buffer = Data(buffer[start...])
        }
        if !buffer.isEmpty { emit(String(decoding: buffer, as: UTF8.self)) }
    }
}
