import AppKit
import Observation
import SealKit
import UserNotifications

struct HistoryItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var author: String
    var url: String
    var thumbnail: URL?
    var path: String
    var site: String
    var date = Date()

    var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

struct CommandTemplate: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var text: String
}

enum DownloadState: Equatable {
    case queued, running, finished, cancelled
    case failed(String)

    var isActive: Bool { self == .queued || self == .running }
}

@MainActor @Observable
final class DownloadTask: Identifiable {
    enum Kind {
        case media(playlistIndex: Int?)
        case command(CommandTemplate)
    }

    let id = UUID()
    let url: String
    let kind: Kind
    let options: DownloadOptions
    var title: String
    var author = ""
    var site = ""
    var thumbnail: URL?
    var state = DownloadState.queued
    var fraction: Double?
    var speed = ""
    var eta = ""
    var files: [String] = []
    var log: [String] = []
    @ObservationIgnored var process: ToolProcess?
    @ObservationIgnored var work: Task<Void, Never>?

    init(url: String, kind: Kind, options: DownloadOptions, info: MediaInfo? = nil) {
        self.url = url
        self.kind = kind
        self.options = options
        title = options.title.isEmpty ? (info?.displayTitle ?? url) : options.title
        author = info?.author ?? ""
        site = info?.extractorKey ?? ""
        thumbnail = info?.thumbnailURL
    }

    func append(_ line: String) {
        log.append(line)
        if log.count > 600 { log.removeFirst(log.count - 500) }
    }
}

@MainActor @Observable
final class AppModel {
    var options: DownloadOptions { didSet { save(options, "options") } }
    var maxConcurrent: Int { didSet { UserDefaults.standard.set(maxConcurrent, forKey: "maxConcurrent"); pump() } }
    var privateMode: Bool { didSet { UserDefaults.standard.set(privateMode, forKey: "privateMode") } }
    var customYtdlp: String { didSet { UserDefaults.standard.set(customYtdlp, forKey: "ytdlpPath"); refreshTools() } }
    var templates: [CommandTemplate] { didSet { save(templates, "templates") } }
    var history: [HistoryItem] = [] { didSet { saveHistory() } }
    var queue: [DownloadTask] = []
    var tools = Tools.locate()

    var showingNewDownload = false
    var draftLink = ""
    var section = Section.queue

    enum Section: String, CaseIterable, Identifiable {
        case queue = "Downloads", library = "Library", commands = "Commands"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .queue: "arrow.down.circle"
            case .library: "square.stack"
            case .commands: "terminal"
            }
        }
    }

    private static let support: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "Seal")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private var historyURL: URL { Self.support.appending(path: "history.json") }
    private var archivePath: String { Self.support.appending(path: "archive.txt").path }

    var activeCount: Int { queue.count { $0.state.isActive } }

    init() {
        let defaults = UserDefaults.standard
        var stored = defaults.data(forKey: "options").flatMap(DownloadOptions.decode) ?? DownloadOptions()
        let downloads = URL.downloadsDirectory.appending(path: "Seal").path
        if stored.videoDirectory.isEmpty { stored.videoDirectory = downloads }
        if stored.audioDirectory.isEmpty { stored.audioDirectory = downloads + "/Audio" }
        options = stored
        maxConcurrent = defaults.object(forKey: "maxConcurrent") as? Int ?? 3
        privateMode = defaults.bool(forKey: "privateMode")
        customYtdlp = defaults.string(forKey: "ytdlpPath") ?? ""
        templates = defaults.data(forKey: "templates")
            .flatMap { try? JSONDecoder().decode([CommandTemplate].self, from: $0) }
            ?? [CommandTemplate(name: "Best MP4", text: "-S proto,vcodec:h264,ext\n--merge-output-format mp4")]
        history = (try? Data(contentsOf: Self.support.appending(path: "history.json")))
            .flatMap { try? JSONDecoder().decode([HistoryItem].self, from: $0) } ?? []
        refreshTools()
    }

    func refreshTools() { tools = Tools.locate(customYtdlp: customYtdlp) }

    private func save(_ value: some Encodable, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private func saveHistory() {
        try? JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
    }

    // MARK: Queue

    func newDownload(link: String? = nil) {
        draftLink = link ?? Links.extract(from: NSPasteboard.general.string(forType: .string) ?? "").joined(separator: "\n")
        showingNewDownload = true
    }

    func enqueue(_ tasks: [DownloadTask]) {
        guard !tasks.isEmpty else { return }
        queue.insert(contentsOf: tasks, at: 0)
        section = .queue
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        pump()
    }

    private func pump() {
        var running = queue.count { $0.state == .running }
        // Newest sit at the top of the list, so the oldest queued one is last.
        for task in queue.reversed() where task.state == .queued {
            guard running < maxConcurrent else { break }
            start(task)
            running += 1
        }
    }

    private func start(_ task: DownloadTask) {
        task.state = .running
        task.work = Task {
            await run(task)
            pump()
        }
    }

    private func run(_ task: DownloadTask) async {
        guard task.state == .running else { return }
        guard let ytdlp = tools.ytdlp else {
            task.state = .failed("yt-dlp is not installed. See Settings → Tools.")
            return
        }
        var arguments: [String]
        var temporary: URL?
        switch task.kind {
        case .media(let index):
            arguments = Arguments.download(url: task.url, options: task.options, playlistIndex: index,
                                           archive: archivePath)
        case .command(let template):
            let file = FileManager.default.temporaryDirectory.appending(path: "seal-\(task.id.uuidString).conf")
            do { try template.text.write(to: file, atomically: true, encoding: .utf8) }
            catch { task.state = .failed(error.localizedDescription); return }
            temporary = file
            arguments = Arguments.custom(configPath: file.path, options: task.options,
                                         urls: Links.extract(from: task.url))
        }
        if let ffmpeg = tools.ffmpeg {
            arguments.insert(contentsOf: ["--ffmpeg-location", ffmpeg.deletingLastPathComponent().path], at: 0)
        }
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }

        let process = ToolProcess(executable: ytdlp, arguments: arguments, searchPath: tools.searchPath)
        task.process = process
        let (lines, feed) = AsyncStream.makeStream(of: String.self)
        let consumer = Task { @MainActor in
            for await line in lines { handle(line, task) }
        }
        var failure: String?
        do {
            let status = try await process.run { line, _ in feed.yield(line) }
            if status != 0 { failure = "yt-dlp exited with status \(status)." }
        } catch {
            failure = error.localizedDescription
        }
        feed.finish()
        await consumer.value
        task.process = nil

        if process.wasCancelled {
            task.state = .cancelled
        } else if let failure {
            let reported = task.log.last { $0.hasPrefix("ERROR:") }
            task.state = .failed(reported.map { String($0.dropFirst(7)) } ?? failure)
        } else {
            task.state = .finished
            task.fraction = 1
            record(task)
            notify(task)
        }
    }

    private func handle(_ line: String, _ task: DownloadTask) {
        switch OutputLine(line) {
        case let .progress(fraction, speed, eta):
            task.fraction = fraction
            task.speed = speed
            task.eta = eta
        case .file(let path):
            task.files.append(path)
        case .error, .other:
            task.append(line)
        }
    }

    private func record(_ task: DownloadTask) {
        guard !privateMode, case .media = task.kind else { return }
        let items = task.files.map { path in
            HistoryItem(
                title: task.title == task.url ? URL(filePath: path).deletingPathExtension().lastPathComponent : task.title,
                author: task.author, url: task.url, thumbnail: task.thumbnail, path: path, site: task.site)
        }
        history.insert(contentsOf: items, at: 0)
    }

    private func notify(_ task: DownloadTask) {
        guard Bundle.main.bundleIdentifier != nil, !NSApp.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = "Download finished"
        content.body = task.title
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: task.id.uuidString, content: content, trigger: nil))
    }

    func cancel(_ task: DownloadTask) {
        if let process = task.process { process.cancel() }
        else if task.state.isActive { task.state = .cancelled }
    }

    func retry(_ task: DownloadTask) {
        task.state = .queued
        task.fraction = nil
        task.files = []
        task.log = []
        pump()
    }

    func cancelAll() { queue.forEach(cancel) }

    func clearFinished() { queue.removeAll { !$0.state.isActive } }

    // MARK: Library

    func forget(_ ids: Set<HistoryItem.ID>) { history.removeAll { ids.contains($0.id) } }

    func trash(_ ids: Set<HistoryItem.ID>) {
        let removed = history.filter { ids.contains($0.id) }.filter { item in
            !item.exists || (try? FileManager.default.trashItem(at: URL(filePath: item.path), resultingItemURL: nil)) != nil
        }
        forget(Set(removed.map(\.id)))
    }
}
