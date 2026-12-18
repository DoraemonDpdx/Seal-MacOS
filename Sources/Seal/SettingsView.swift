import AppKit
import SealKit
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Format", systemImage: "film") { FormatSettings() }
            Tab("Subtitles", systemImage: "captions.bubble") { SubtitleSettings() }
            Tab("Network", systemImage: "network") { NetworkSettings() }
            Tab("Tools", systemImage: "wrench.and.screwdriver") { ToolSettings() }
        }
        .frame(width: 560, height: 440)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Folders") {
                FolderRow(title: "Video", path: $model.options.videoDirectory)
                FolderRow(title: "Audio", path: $model.options.audioDirectory)
                Toggle("Subfolder for each website", isOn: $model.options.subfolderPerSite)
                Toggle("Subfolder for each playlist", isOn: $model.options.subfolderPerPlaylist)
            }
            Section("Files") {
                TextField("Name template", text: $model.options.outputTemplate)
                Toggle("Restrict names to plain characters", isOn: $model.options.restrictFilenames)
                Toggle("Skip anything downloaded before", isOn: $model.options.useDownloadArchive)
            }
            Section {
                Stepper("Simultaneous downloads: \(model.maxConcurrent)", value: $model.maxConcurrent, in: 1...8)
                Toggle("Private mode (keep no history)", isOn: $model.privateMode)
            }
        }
        .formStyle(.grouped)
    }
}

private struct FolderRow: View {
    let title: String
    @Binding var path: String

    var body: some View {
        LabeledContent(title) {
            Text((path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
            Button("Choose…") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.canCreateDirectories = true
                if panel.runModal() == .OK, let url = panel.url { path = url.path }
            }
        }
    }
}

private struct FormatSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Toggle("Download audio only by default", isOn: $model.options.audioOnly)
                FormatPickers(options: $model.options)
                TextField("Custom sort fields (-S)", text: $model.options.sortingFields)
            }
            Section("Embedding") {
                Toggle("Metadata", isOn: $model.options.embedMetadata)
                Toggle("Thumbnail in video files", isOn: $model.options.embedThumbnail)
                Toggle("Crop audio artwork to a square", isOn: $model.options.cropArtwork)
                Toggle("Save video as MKV", isOn: $model.options.mergeToMKV)
            }
            Section("SponsorBlock") {
                Toggle("Remove segments", isOn: $model.options.sponsorBlock)
                TextField("Categories", text: $model.options.sponsorBlockCategories)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SubtitleSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Toggle("Download subtitles", isOn: $model.options.downloadSubtitles)
            TextField("Languages", text: $model.options.subtitleLanguages)
            Toggle("Include automatic captions", isOn: $model.options.autoSubtitles)
            Toggle("Embed in video files", isOn: $model.options.embedSubtitles)
            Picker("Convert to", selection: $model.options.subtitleFormat) {
                ForEach(SubtitleFormat.allCases, id: \.self) {
                    Text($0 == .original ? "Keep original" : $0.rawValue.uppercased()).tag($0)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct NetworkSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Speed") {
                Stepper("Fragments at once: \(model.options.concurrentFragments)",
                        value: $model.options.concurrentFragments, in: 1...16)
                Toggle("Use aria2c", isOn: $model.options.useAria2c)
                    .disabled(model.tools.aria2c == nil && !model.options.useAria2c)
                TextField("Limit (KB/s, 0 for none)", value: $model.options.rateLimitKB, format: .number)
            }
            Section("Connection") {
                TextField("Proxy", text: $model.options.proxy, prompt: Text("socks5://127.0.0.1:1080"))
                Toggle("Force IPv4", isOn: $model.options.forceIPv4)
                TextField("User agent", text: $model.options.userAgent)
            }
            Section("Cookies") {
                Picker("Use cookies from", selection: $model.options.cookieBrowser) {
                    ForEach(CookieBrowser.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                TextField("Or a cookies.txt file", text: $model.options.cookieFile, prompt: Text("Path"))
            }
        }
        .formStyle(.grouped)
    }
}

private struct ToolSettings: View {
    @Environment(AppModel.self) private var model
    @State private var version = ""
    @State private var output = ""
    @State private var updating = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                LabeledContent("yt-dlp", value: model.tools.ytdlp.map { "\(version)  \($0.path)" } ?? "Not found")
                LabeledContent("ffmpeg", value: model.tools.ffmpeg?.path ?? "Not found")
                LabeledContent("aria2c", value: model.tools.aria2c?.path ?? "Not found")
                TextField("Custom yt-dlp path", text: $model.customYtdlp)
                Toggle("Verbose logs", isOn: $model.options.verbose)
            } footer: {
                Text("Seal runs the tools installed on this Mac. Install them with “brew install yt-dlp ffmpeg”.")
            }
            Section {
                HStack {
                    Button("Update yt-dlp") { Task { await update() } }
                        .disabled(model.tools.ytdlp == nil || updating)
                    Button("Check Again") { model.refreshTools(); Task { await readVersion() } }
                    if updating { ProgressView().controlSize(.small) }
                }
                if !output.isEmpty {
                    Text(output).font(.caption.monospaced()).textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .task { await readVersion() }
    }

    private func readVersion() async {
        guard let ytdlp = model.tools.ytdlp else { version = ""; return }
        version = await capture(ytdlp, ["--version"])
    }

    /// Homebrew installs refuse `yt-dlp -U`, so those are upgraded through brew.
    private func update() async {
        guard let ytdlp = model.tools.ytdlp else { return }
        updating = true
        let prefix = ytdlp.deletingLastPathComponent()
        let brew = prefix.appending(path: "brew")
        let fromBrew = ytdlp.resolvingSymlinksInPath().path.contains("/Cellar/")
        output = fromBrew
            ? await capture(brew, ["upgrade", "yt-dlp"])
            : await capture(ytdlp, ["-U"])
        updating = false
        await readVersion()
    }

    private func capture(_ tool: URL, _ arguments: [String]) async -> String {
        let collected = Collected()
        let process = ToolProcess(executable: tool, arguments: arguments, searchPath: model.tools.searchPath)
        do { _ = try await process.run { line, _ in collected.add(line) } }
        catch { return error.localizedDescription }
        return collected.text
    }
}

private final class Collected: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var text: String { lock.withLock { lines.suffix(8).joined(separator: "\n") } }
}
