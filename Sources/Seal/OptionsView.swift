import AppKit
import SealKit
import SwiftUI

/// Everything about one download, shown both as a sheet in the main window and as the quick panel.
struct DownloadForm: View {
    @Environment(AppModel.self) private var model
    @State var link: String
    let autoPreview: Bool
    let close: () -> Void

    private enum Kind { case video, audio, command }

    @State private var options = DownloadOptions()
    @State private var kind = Kind.video
    @State private var info: MediaInfo?
    @State private var error = ""
    @State private var lookup: Task<Void, Never>?
    @State private var chosen = Set<Int>()
    @State private var videoStream = ""
    @State private var audioStream = ""
    @State private var languages = Set<String>()
    @State private var templateID: CommandTemplate.ID?
    @State private var useCustomFolder = false
    @State private var showAdvanced = false

    private var links: [String] { Links.extract(from: link) }
    private var isPlaylist: Bool { info?.entries != nil }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                GlassField(prompt: "https://…", text: $link, symbol: "link")
                if lookup != nil {
                    ProgressView().controlSize(.small).frame(width: 30)
                } else {
                    GlassIconButton("Preview formats", "sparkle.magnifyingglass") { fetch() }
                        .disabled(links.count != 1)
                }
            }
            .padding(.horizontal, 16)

            ScrollView {
                VStack(spacing: 10) {
                    if !error.isEmpty {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                            .font(.callout).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).card(radius: 14, padding: 12)
                    }
                    if let info { preview(info) }
                    typeCard
                    if kind == .command { commandCard } else {
                        qualityCard
                        extrasCard
                        saveCard
                        advancedCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }

            HStack {
                Button("Cancel", action: close).buttonStyle(.pill).keyboardShortcut(.cancelAction)
                Spacer()
                Button(action: download) {
                    Label(downloadTitle, systemImage: "arrow.down").padding(.horizontal, 10)
                }
                .buttonStyle(.pillProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canDownload)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .onAppear(perform: load)
        .onChange(of: link) { reset() }
        .onChange(of: kind) { videoStream = ""; audioStream = "" }
        .onDisappear { lookup?.cancel() }
    }

    // MARK: Cards

    private var typeCard: some View {
        VStack(spacing: 12) {
            GlassSegments(selection: $kind, options: [(.video, "Video"), (.audio, "Audio"), (.command, "Command")])
            if kind != .command {
                Toggle("Download playlist", isOn: $options.downloadPlaylist)
                    .onChange(of: options.downloadPlaylist) { if info != nil || autoPreview { fetch() } }
            }
            Toggle("Incognito (not kept in History)", isOn: $options.incognito)
        }
        .card(radius: 14, padding: 12)
    }

    private var commandCard: some View {
        row("Template") {
            GlassMenu(selection: $templateID, options: model.templates.map { (Optional($0.id), $0.name) })
        }
        .card(radius: 14, padding: 12)
    }

    private var qualityCard: some View {
        VStack(spacing: 10) {
            if kind == .audio {
                row("Audio format") {
                    GlassMenu(selection: $options.audioFormat, options: AudioFormat.allCases.map {
                        ($0, $0 == .original ? "Original" : $0.rawValue.uppercased())
                    })
                }
            } else {
                row("Quality") {
                    GlassMenu(selection: $options.resolution, options: VideoResolution.allCases.map { ($0, $0.label) })
                }
                row("Prefer") {
                    GlassMenu(selection: $options.videoPreset, options: VideoPreset.allCases.map { ($0, $0.label) })
                }
            }
            if let formats = info?.formats, !isPlaylist {
                if kind == .video {
                    row("Video stream") {
                        GlassMenu(selection: $videoStream, options: [("", "Automatic")]
                            + formats.filter(\.hasVideo).reversed().map { ($0.formatID, $0.summary) })
                    }
                }
                row("Audio stream") {
                    GlassMenu(selection: $audioStream, options: [("", "Automatic")]
                        + formats.filter { $0.hasAudio && !$0.hasVideo }.reversed().map { ($0.formatID, $0.summary) })
                }
            }
        }
        .card(radius: 14, padding: 12)
    }

    private var extrasCard: some View {
        VStack(spacing: 10) {
            Toggle("Save thumbnail image", isOn: $options.saveThumbnail)
            Toggle("Embed metadata", isOn: $options.embedMetadata)
            if kind == .audio {
                Toggle("Crop cover art to a square", isOn: $options.cropArtwork)
                    .disabled(!options.embedMetadata)
            } else {
                Toggle("Embed thumbnail", isOn: $options.embedThumbnail)
                Toggle("Save as MKV", isOn: $options.mergeToMKV)
            }
            Toggle("Subtitles", isOn: $options.downloadSubtitles)
            if options.downloadSubtitles {
                if let available = info?.subtitleLanguages, !available.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(available, id: \.self) { code in
                                Button(code) { languages.formSymmetricDifference([code]) }
                                    .buttonStyle(GlassButtonStyle2(prominent: languages.contains(code)))
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .scrollIndicators(.never)
                }
                if languages.isEmpty {
                    GlassField(prompt: "Languages, such as en.*,hi", text: $options.subtitleLanguages)
                }
                Toggle("Include automatic captions", isOn: $options.autoSubtitles)
                if kind == .video { Toggle("Embed subtitles", isOn: $options.embedSubtitles) }
                row("Convert to") {
                    GlassMenu(selection: $options.subtitleFormat, options: SubtitleFormat.allCases.map {
                        ($0, $0 == .original ? "Keep original" : $0.rawValue.uppercased())
                    })
                }
            }
        }
        .card(radius: 14, padding: 12)
    }

    private var saveCard: some View {
        VStack(spacing: 10) {
            row("Save to") {
                GlassSegments(selection: Binding(get: { useCustomFolder }, set: { custom in
                    useCustomFolder = custom
                    if custom && model.customFolder.isEmpty { chooseFolder() }
                }), options: [(false, kind == .audio ? "Audio folder" : "Video folder"), (true, "Custom")])
                .frame(width: 220)
            }
            HStack {
                Text((folder as NSString).abbreviatingWithTildeInPath)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Spacer()
                if useCustomFolder { Button("Choose…", action: chooseFolder).buttonStyle(.pill) }
            }
            if links.count == 1 && !isPlaylist {
                GlassField(prompt: "File name (from the video if empty)", text: $options.title, symbol: "pencil")
            }
        }
        .card(radius: 14, padding: 12)
    }

    private var advancedCard: some View {
        VStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showAdvanced.toggle() }
            } label: {
                HStack {
                    Text("Advanced").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right").rotationEffect(.degrees(showAdvanced ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showAdvanced {
                row("Clip") {
                    HStack(spacing: 6) {
                        GlassField(prompt: "0:00", text: $options.clipStart).frame(width: 90)
                        Text("to").foregroundStyle(.secondary)
                        GlassField(prompt: "end", text: $options.clipEnd).frame(width: 90)
                    }
                }
                Toggle("Split into chapters", isOn: $options.splitChapters)
                Toggle("Detailed output", isOn: $options.verbose)
                Toggle("Restrict file name characters", isOn: $options.restrictFilenames)
                Toggle("Skip if downloaded before", isOn: $options.useDownloadArchive)
                NetworkOptions(options: $options)
            }
        }
        .card(radius: 14, padding: 12)
    }

    @ViewBuilder private func preview(_ info: MediaInfo) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Thumbnail(url: info.thumbnailURL, symbol: info.isPlaylist ? "list.triangle" : "film", width: 132)
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.displayTitle).font(.system(size: 13, weight: .semibold)).lineLimit(3)
                    Text([info.author, info.duration.map(format(duration:)) ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if let entries = info.entries {
                HStack {
                    Text("\(chosen.count) of \(entries.count) selected").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(chosen.isEmpty ? "Select All" : "Select None") {
                        chosen = chosen.isEmpty ? all(entries) : []
                    }
                    .buttonStyle(.pill)
                }
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                            let on = chosen.contains(index + 1)
                            Button { chosen.formSymmetricDifference([index + 1]) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                    Text(entry?.displayTitle ?? "Unavailable").lineLimit(1)
                                    Spacer()
                                }
                                .padding(.vertical, 4).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(entry == nil)
                        }
                    }
                }
                .frame(height: 150)
            }
        }
        .card(radius: 14, padding: 12)
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 10)
            control()
        }
    }

    // MARK: Actions

    private var folder: String {
        useCustomFolder && !model.customFolder.isEmpty ? model.customFolder
            : kind == .audio ? model.options.audioDirectory : model.options.videoDirectory
    }

    private var canDownload: Bool {
        guard !links.isEmpty, model.tools.ytdlp != nil else { return false }
        if kind == .command { return templateID != nil }
        return !isPlaylist || !chosen.isEmpty
    }

    private var downloadTitle: String {
        if kind == .command { return "Run" }
        if isPlaylist { return "Download \(chosen.count)" }
        return links.count > 1 ? "Download \(links.count)" : "Download"
    }

    private func load() {
        options = model.options
        options.formatID = ""
        options.incognito = model.privateMode
        kind = options.audioOnly ? .audio : .video
        templateID = model.templates.first?.id
        if autoPreview && links.count == 1 { fetch() }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { model.customFolder = url.path }
        if model.customFolder.isEmpty { useCustomFolder = false }
    }

    private func all(_ entries: [MediaInfo?]) -> Set<Int> {
        Set(entries.indices.filter { entries[$0] != nil }.map { $0 + 1 })
    }

    private func reset() {
        lookup?.cancel()
        lookup = nil
        info = nil
        error = ""
        chosen = []
        videoStream = ""
        audioStream = ""
        languages = []
    }

    private func fetch() {
        guard links.count == 1, let url = links.first, model.tools.ytdlp != nil else { return }
        reset()
        var request = options
        request.audioOnly = kind == .audio
        let playlist = options.downloadPlaylist
        let tools = model.tools
        let sent = model.streams[url]
        lookup = Task {
            do {
                var result = try await Engine.fetchInfo(url: url, options: request, playlist: playlist,
                                                        tools: tools, stream: sent)
                try Task.checkCancellation()
                if let title = sent?.title, !title.isEmpty { result.title = title }
                info = result
                if let entries = result.entries { chosen = all(entries) }
            } catch {
                if Task.isCancelled { return }
                if !(await findStream(on: url, options: request, tools: tools)) {
                    if Task.isCancelled { return }
                    self.error = error.localizedDescription
                }
            }
            lookup = nil
        }
    }

    /// For pages yt-dlp can't read: finds the stream the page's player loads and previews that.
    private func findStream(on url: String, options request: DownloadOptions, tools: Tools) async -> Bool {
        guard let page = URL(string: url),
              let stream = await PageSniffer.find(on: page, privately: request.incognito || model.privateMode),
              var result = try? await Engine.fetchInfo(url: url, options: request, playlist: false,
                                                       tools: tools, stream: stream),
              !Task.isCancelled else { return false }
        model.streams[url] = stream
        if !stream.title.isEmpty { result.title = stream.title }
        info = result
        return true
    }

    private func download() {
        var final = options
        final.audioOnly = kind == .audio
        final.customDirectory = useCustomFolder ? model.customFolder : ""
        final.formatID = if kind == .audio {
            audioStream
        } else {
            switch (videoStream, audioStream) {
            case ("", ""): ""
            case (let v, ""): "\(v)+ba/\(v)"
            case ("", let a): "bv*+\(a)"
            case (let v, let a): "\(v)+\(a)"
            }
        }
        if !languages.isEmpty { final.subtitleLanguages = languages.sorted().joined(separator: ",") }

        let tasks: [DownloadTask]
        if kind == .command {
            guard let template = model.templates.first(where: { $0.id == templateID }) else { return }
            tasks = [DownloadTask(url: links.joined(separator: " "), kind: .command(template), options: final)]
        } else if let entries = info?.entries, let url = links.first {
            final.title = ""
            tasks = chosen.sorted().reversed().map { index in
                DownloadTask(url: url, kind: .media(playlistIndex: index), options: final, info: entries[index - 1])
            }
        } else {
            if links.count > 1 { final.title = "" }
            tasks = links.reversed().map {
                DownloadTask(url: $0, kind: .media(playlistIndex: nil), options: final, info: info)
            }
        }
        // Type and quality are remembered for next time; everything else is a one-off.
        if kind != .command {
            model.options.audioOnly = final.audioOnly
            model.options.resolution = final.resolution
            model.options.videoPreset = final.videoPreset
            model.options.audioFormat = final.audioFormat
        }
        model.enqueue(tasks)
        close()
    }

    private func format(duration: Double) -> String {
        Duration.seconds(duration).formatted(.time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

/// Connection options, shared by Settings and each download.
struct NetworkOptions: View {
    @Environment(AppModel.self) private var model
    @Binding var options: DownloadOptions

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Speed limit")
                GlassSlider("Speed limit in kilobytes per second", value: $options.rateLimitKB, in: 0...20000, step: 500)
                Text(options.rateLimitKB == 0 ? "Off" : "\(options.rateLimitKB) KB/s")
                    .font(.caption).monospacedDigit().frame(width: 74, alignment: .trailing)
            }
            HStack {
                Text("Threads")
                GlassSlider("Fragments downloaded at once", value: $options.concurrentFragments, in: 1...16)
                Text("\(options.concurrentFragments)").font(.caption).monospacedDigit().frame(width: 74, alignment: .trailing)
            }
            Toggle(isOn: $options.useAria2c) {
                Text("aria2c external downloader")
                if model.tools.aria2c == nil {
                    Text("Install with “brew install aria2”").font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(model.tools.aria2c == nil && !options.useAria2c)
            Toggle("Force IPv4", isOn: $options.forceIPv4)
            GlassField(prompt: "Proxy, such as socks5://127.0.0.1:1080", text: $options.proxy, symbol: "network")
            HStack {
                Text("Browser cookies")
                Spacer()
                GlassMenu(selection: $options.cookieBrowser,
                          options: CookieBrowser.allCases.map { ($0, $0.rawValue.capitalized) })
            }
            if !options.cookieFile.isEmpty {
                Label("A cookies file is in use and takes priority.", systemImage: "key")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

extension VideoResolution {
    var label: String {
        switch self {
        case .best: "Best available"
        case .smallest: "Smallest"
        default: "\(rawValue)p"
        }
    }
}

extension VideoPreset {
    var label: String {
        switch self {
        case .compatibility: "Compatibility (H.264)"
        case .quality: "Quality (AV1)"
        case .unspecified: "No preference"
        }
    }
}

extension MediaFormat {
    var summary: String {
        [height.map { "\(Int($0))p" } ?? note ?? "",
         fps.map { $0 > 30 ? "\(Int($0)) fps" : "" } ?? "",
         ext ?? "",
         (hasVideo ? vcodec : acodec)?.split(separator: ".").first.map(String.init) ?? "",
         size.map { Int64($0).formatted(.byteCount(style: .file)) } ?? "",
         "(\(formatID))"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
