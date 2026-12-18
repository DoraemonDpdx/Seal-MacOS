import AppKit
import Observation
import QuickLookThumbnailing
import SealKit

struct HistoryItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var author: String
    var url: String
    var thumbnail: URL?
    var path: String
    var site: String
    var date = Date()
    var audio: Bool?
    var thumbnailFile: String?

    var exists: Bool { FileManager.default.fileExists(atPath: path) }
    var source: SourceSite { SourceSite(link: url) }
    var fileURL: URL { URL(filePath: path) }
    var image: URL? {
        thumbnailFile.map { AppModel.thumbnails.appending(path: $0) } ?? thumbnail
    }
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

enum Appearance: String, CaseIterable {
    case system, light, dark

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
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
    /// Set while Seal looks through the page for a stream.
    var searching = false
    @ObservationIgnored var process: ToolProcess?

    init(url: String, kind: Kind, options: DownloadOptions, info: MediaInfo? = nil) {
        self.url = url
        self.kind = kind
        self.options = options
        title = options.title.isEmpty ? (info?.displayTitle ?? url) : options.title
        author = info?.author ?? ""
        site = info?.extractorKey ?? ""
        thumbnail = info?.thumbnailURL
    }

    func apply(_ info: MediaInfo) {
        if options.title.isEmpty, let name = info.title { title = name }
        if !info.author.isEmpty { author = info.author }
        if let key = info.extractorKey { site = key }
        if let url = info.thumbnailURL { thumbnail = url }
    }

    func append(_ line: String) {
        log.append(line)
        if log.count > 800 { log.removeFirst(log.count - 600) }
    }
}

@MainActor @Observable
final class AppModel {
    var options: DownloadOptions { didSet { save(options, "options") } }
    var maxConcurrent: Int { didSet { defaults.set(maxConcurrent, forKey: "maxConcurrent"); pump() } }
    var privateMode: Bool { didSet { defaults.set(privateMode, forKey: "privateMode") } }
    var askBeforeDownload: Bool { didSet { defaults.set(askBeforeDownload, forKey: "askBeforeDownload") } }
    var notifyFinished: Bool { didSet { defaults.set(notifyFinished, forKey: "notifyFinished") } }
    var notifyFailed: Bool { didSet { defaults.set(notifyFailed, forKey: "notifyFailed") } }
    var notificationSound: Bool { didSet { defaults.set(notificationSound, forKey: "notificationSound") } }
    var customFolder: String { didSet { defaults.set(customFolder, forKey: "customFolder") } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance"); applyAppearance() } }
    var customYtdlp: String { didSet { defaults.set(customYtdlp, forKey: "ytdlpPath"); refreshTools() } }
    var templates: [CommandTemplate] { didSet { save(templates, "templates") } }
    var history: [HistoryItem] = [] { didSet { saveHistory() } }
    var queue: [DownloadTask] = []
    /// Streams already found on pages, so a preview and its download only look once.
    @ObservationIgnored var streams: [String: MediaStream] = [:]
    var tools = Tools.locate()
    var ytdlpVersion = ""
    var updateMessage = ""
    var updating = false
    var installingFFmpeg = false
    var ffmpegMessage = ""

    var section = Page.downloads
    var draftLink = ""
    var showingNewDownload = false

    enum Page: String, CaseIterable, Identifiable {
        case downloads = "Downloads", history = "History", commands = "Commands"
        case settings = "Settings", about = "About"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .downloads: "arrow.down.circle.fill"
            case .history: "clock.arrow.circlepath"
            case .commands: "terminal.fill"
            case .settings: "gearshape.fill"
            case .about: "info.circle.fill"
            }
        }
    }

    nonisolated static let support: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "Seal")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    nonisolated static let thumbnails: URL = {
        let url = support.appending(path: "thumbnails")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    nonisolated static let cookiesFile = support.appending(path: "cookies.txt")
    private let managed = ManagedYtdlp(folder: AppModel.support.appending(path: "bin"))
    private var historyURL: URL { Self.support.appending(path: "history.json") }
    private var archivePath: String { Self.support.appending(path: "archive.txt").path }
    private let defaults = UserDefaults.standard

    var activeCount: Int { queue.count { $0.state.isActive } }

    init() {
        let defaults = UserDefaults.standard
        var stored = defaults.data(forKey: "options").flatMap(DownloadOptions.decode) ?? DownloadOptions()
        let downloads = URL.downloadsDirectory.appending(path: "Seal").path
        if stored.videoDirectory.isEmpty { stored.videoDirectory = downloads }
        if stored.audioDirectory.isEmpty { stored.audioDirectory = downloads + "/Audio" }
        stored.sponsorBlock = false
        options = stored
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        maxConcurrent = defaults.object(forKey: "maxConcurrent") as? Int ?? 3
        privateMode = flag("privateMode", false)
        askBeforeDownload = flag("askBeforeDownload", true)
        notifyFinished = flag("notifyFinished", true)
        notifyFailed = flag("notifyFailed", true)
        notificationSound = flag("notificationSound", true)
        customFolder = defaults.string(forKey: "customFolder") ?? ""
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        customYtdlp = defaults.string(forKey: "ytdlpPath") ?? ""
        templates = defaults.data(forKey: "templates")
            .flatMap { try? JSONDecoder().decode([CommandTemplate].self, from: $0) }
            ?? [CommandTemplate(name: "Best MP4", text: "-S proto,vcodec:h264,ext\n--merge-output-format mp4")]
        history = (try? Data(contentsOf: Self.support.appending(path: "history.json")))
            .flatMap { try? JSONDecoder().decode([HistoryItem].self, from: $0) } ?? []
        if let resources = Bundle.main.resourceURL {
            do { try managed.seed(from: resources) }
            catch { updateMessage = "Could not install the bundled yt-dlp: \(error.localizedDescription)" }
        }
        refreshTools()
    }

    func applyAppearance() { NSApp?.appearance = appearance.appearance }

    private func save(_ value: some Encodable, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private func saveHistory() {
        try? JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
    }

    // MARK: yt-dlp

    var ffmpeg: FFmpegInstaller { FFmpegInstaller(folder: Self.support.appending(path: "bin")) }

    func installFFmpeg() async {
        guard !installingFFmpeg else { return }
        installingFFmpeg = true
        ffmpegMessage = ""
        defer { installingFFmpeg = false }
        do {
            try await ffmpeg.install()
            refreshTools()
        } catch {
            ffmpegMessage = error.localizedDescription
        }
    }

    func refreshTools() {
        tools = Tools.locate(customYtdlp: customYtdlp, managed: managed.binary, managedFFmpeg: ffmpeg.binary)
        Task { await readVersion() }
    }

    private func readVersion() async {
        guard let ytdlp = tools.ytdlp else { ytdlpVersion = ""; return }
        ytdlpVersion = await capture(ytdlp, ["--version"])
    }

    /// Updates the copy Seal manages. A yt-dlp the user pointed Seal at is left alone.
    func updateYtdlp() async {
        guard !updating, customYtdlp.isEmpty, FileManager.default.isExecutableFile(atPath: managed.binary.path) else {
            updateMessage = "Remove the custom yt-dlp path to update the bundled copy."
            return
        }
        guard !queue.contains(where: { $0.state == .running }) else {
            updateMessage = "Wait for the running downloads to finish first."
            return
        }
        updating = true
        updateMessage = "Checking for a newer yt-dlp…"
        updateMessage = await capture(managed.binary, ["-U"])
        let version = await capture(managed.binary, ["--version"])
        managed.record(version: version)
        ytdlpVersion = version
        updating = false
        pump()
    }

    private func capture(_ tool: URL, _ arguments: [String]) async -> String {
        let collected = Collected()
        let process = ToolProcess(executable: tool, arguments: arguments, searchPath: tools.searchPath)
        do { _ = try await process.run { line, _ in collected.add(line) } }
        catch { return error.localizedDescription }
        return collected.text
    }

    // MARK: Adding downloads

    /// The entry point for links from outside the form: paste, drop, Services, menu bar and sharing.
    /// Downloads asked for from a browser extension. Its bridge leaves them in a folder only this user can
    /// write to, so unlike a seal:// link they can start without asking again.
    func drainInbox() {
        let folder = Self.support.appending(path: "inbox")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            let request = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(BrowserRequest.self, from: $0) }
            try? FileManager.default.removeItem(at: file)
            guard let request, let link = request.link else { continue }
            streams[link] = request.stream ?? streams[link]
            var chosen = request.apply(to: options)
            chosen.incognito = privateMode
            enqueue([DownloadTask(url: link, kind: .media(playlistIndex: nil), options: chosen)])
            section = .downloads
        }
    }

    func quickDownload(_ links: [String], alwaysAsk: Bool = false) {
        guard !links.isEmpty else { return }
        if askBeforeDownload || alwaysAsk {
            QuickPanel.show(model: self, link: links.joined(separator: "\n"))
        } else {
            enqueue(links.reversed().map { DownloadTask(url: $0, kind: .media(playlistIndex: nil), options: options) })
        }
    }

    func newDownload(link: String? = nil) {
        draftLink = link ?? clipboardLinks.joined(separator: "\n")
        NSApp.activate()
        showingNewDownload = true
    }

    var clipboardLinks: [String] {
        Links.extract(from: NSPasteboard.general.string(forType: .string) ?? "")
    }

    func enqueue(_ tasks: [DownloadTask]) {
        guard !tasks.isEmpty else { return }
        queue.insert(contentsOf: tasks, at: 0)
        section = .downloads
        Notifier.shared.requestPermission()
        pump()
    }

    // MARK: Queue

    private func pump() {
        guard !updating else { return }
        var running = queue.count { $0.state == .running }
        // Newest sit at the top of the list, so the oldest queued one is last.
        for task in queue.reversed() where task.state == .queued {
            guard running < maxConcurrent else { break }
            task.state = .running
            running += 1
            Task {
                await run(task)
                pump()
            }
        }
    }

    private func run(_ task: DownloadTask) async {
        guard task.state == .running else { return }
        guard let ytdlp = tools.ytdlp else {
            task.state = .failed("yt-dlp is missing. Reinstall Seal.")
            return
        }
        var arguments: [String]
        var temporary: URL?
        var title: String?
        switch task.kind {
        case .media(let index):
            var options = task.options
            let stream = streams[task.url]
            if let stream, options.title.isEmpty, !stream.title.isEmpty {
                options.title = stream.title
                title = stream.title
            }
            arguments = Arguments.download(url: task.url, options: options, playlistIndex: index,
                                           archive: archivePath)
            if let stream { arguments = stream.redirect(arguments) }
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
            for await line in lines {
                handle(line, task)
                // yt-dlp only knows a stream by its file name.
                if let title, task.title != title { task.title = title }
            }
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

        // yt-dlp couldn't manage the page on its own, so open it and watch what its player loads.
        if failure != nil, !process.wasCancelled, case .media(nil) = task.kind, task.files.isEmpty,
           streams[task.url] == nil, let page = URL(string: task.url) {
            task.searching = true
            let stream = await PageSniffer.find(on: page, privately: incognito(task))
            task.searching = false
            guard task.state == .running else { return }
            if let stream {
                streams[task.url] = stream
                task.log = []
                return await run(task)
            }
        }

        if process.wasCancelled {
            task.state = .cancelled
        } else if let failure {
            let reported = task.log.last { $0.hasPrefix("ERROR:") }
            let message = reported.map { String($0.dropFirst(7)) } ?? failure
            task.state = .failed(message)
            if notifyFailed {
                Notifier.shared.post(id: task.id.uuidString, title: "Download failed",
                                     body: incognito(task) ? "A private download failed." : "\(task.title)\n\(message)",
                                     sound: notificationSound)
            }
        } else {
            task.state = .finished
            task.fraction = 1
            await record(task)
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
        case .info(let info):
            task.apply(info)
        case .error, .other:
            task.append(line)
        }
    }

    private func incognito(_ task: DownloadTask) -> Bool { privateMode || task.options.incognito }

    private func record(_ task: DownloadTask) async {
        var image: URL?
        if !incognito(task), case .media = task.kind {
            for path in task.files {
                var item = HistoryItem(
                    title: task.title == task.url ? URL(filePath: path).deletingPathExtension().lastPathComponent : task.title,
                    author: task.author, url: task.url, thumbnail: task.thumbnail, path: path, site: task.site,
                    audio: task.options.audioOnly)
                item.thumbnailFile = await saveThumbnail(for: item)
                image = item.thumbnailFile.map { Self.thumbnails.appending(path: $0) }
                history.insert(item, at: 0)
            }
        }
        if notifyFinished {
            Notifier.shared.post(id: task.id.uuidString, title: "Download finished",
                                 body: incognito(task) ? "A private download finished." : task.title,
                                 file: incognito(task) ? nil : task.files.first, image: image,
                                 sound: notificationSound)
        }
    }

    /// Keeps a local copy, because thumbnail links from many sites stop working after a while.
    private func saveThumbnail(for item: HistoryItem) async -> String? {
        let name = item.id.uuidString + ".png"
        var image: NSImage?
        if let url = item.thumbnail, ["http", "https"].contains(url.scheme),
           let (data, _) = try? await URLSession.shared.data(from: url) {
            image = NSImage(data: data)
        }
        if image == nil {
            let request = QLThumbnailGenerator.Request(fileAt: item.fileURL, size: CGSize(width: 320, height: 180),
                                                       scale: 2, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
        guard let tiff = image?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
              (try? png.write(to: Self.thumbnails.appending(path: name))) != nil else { return nil }
        return name
    }

    func cancel(_ task: DownloadTask) {
        if let process = task.process { process.cancel() }
        else if task.state.isActive { task.state = .cancelled }
    }

    func retry(_ task: DownloadTask) {
        // A stream the browser sent is its own link; forgetting it would lose what the server expects.
        if streams[task.url]?.url != task.url { streams[task.url] = nil }
        task.state = .queued
        task.fraction = nil
        task.files = []
        task.log = []
        pump()
    }

    func cancelAll() { queue.forEach(cancel) }
    func clearFinished() { queue.removeAll { !$0.state.isActive } }

    // MARK: History

    func forget(_ ids: Set<HistoryItem.ID>) {
        for item in history where ids.contains(item.id) {
            if let file = item.thumbnailFile {
                try? FileManager.default.removeItem(at: Self.thumbnails.appending(path: file))
            }
        }
        history.removeAll { ids.contains($0.id) }
    }

    func trash(_ item: HistoryItem) {
        if item.exists, (try? FileManager.default.trashItem(at: item.fileURL, resultingItemURL: nil)) == nil { return }
        forget([item.id])
    }

    // MARK: Cookies

    /// Stores a cookies.txt readable only by this user and points yt-dlp at it.
    func saveCookies(_ text: String) -> Bool {
        guard NetscapeCookies.looksValid(text),
              FileManager.default.createFile(atPath: Self.cookiesFile.path, contents: Data(text.utf8),
                                             attributes: [.posixPermissions: 0o600]) else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.cookiesFile.path)
        options.cookieFile = Self.cookiesFile.path
        options.cookieBrowser = .none
        return true
    }

    func removeCookies() {
        try? FileManager.default.removeItem(at: Self.cookiesFile)
        options.cookieFile = ""
    }
}

private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var text: String { lock.withLock { lines.suffix(6).joined(separator: "\n") } }
}
