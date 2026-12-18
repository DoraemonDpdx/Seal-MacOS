import SealKit
import SwiftUI

struct NewDownloadView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var link: String
    @State private var options = DownloadOptions()
    @State private var info: MediaInfo?
    @State private var error = ""
    @State private var lookup: Task<Void, Never>?
    @State private var chosen = Set<Int>()

    private var links: [String] { Links.extract(from: link) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Link", text: $link, prompt: Text("https://…"), axis: .vertical)
                        .lineLimit(1...5)
                    if !error.isEmpty {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red).textSelection(.enabled)
                    }
                    if model.tools.ytdlp == nil {
                        Label("yt-dlp is not installed. Run “brew install yt-dlp ffmpeg” in Terminal.",
                              systemImage: "wrench.and.screwdriver")
                    } else if model.tools.ffmpeg == nil {
                        Label("ffmpeg is not installed, so merging and audio conversion will fail.",
                              systemImage: "wrench.and.screwdriver")
                    }
                }
                if let info { preview(info) }
                Section {
                    Picker("Type", selection: $options.audioOnly) {
                        Text("Video").tag(false)
                        Text("Audio").tag(true)
                    }
                    .pickerStyle(.segmented)
                    FormatPickers(options: $options)
                    if let formats = info?.formats, info?.isPlaylist == false {
                        Picker("Exact format", selection: $options.formatID) {
                            Text("Automatic").tag("")
                            ForEach(formats.filter { options.audioOnly ? $0.hasAudio && !$0.hasVideo : $0.hasVideo }.reversed()) { format in
                                // A video-only stream needs an audio stream merged into it.
                                Text(describe(format))
                                    .tag(format.hasVideo && !format.hasAudio ? "\(format.formatID)+ba/\(format.formatID)" : format.formatID)
                            }
                        }
                    }
                }
                Section("Extras") {
                    Toggle("Subtitles", isOn: $options.downloadSubtitles)
                    Toggle("Skip sponsor segments (SponsorBlock)", isOn: $options.sponsorBlock)
                    Toggle("Save thumbnail image", isOn: $options.saveThumbnail)
                    Toggle("Split into chapters", isOn: $options.splitChapters)
                    LabeledContent("Clip") {
                        HStack {
                            TextField("Start", text: $options.clipStart, prompt: Text("0:00"))
                            Text("to")
                            TextField("End", text: $options.clipEnd, prompt: Text("end"))
                        }
                        .labelsHidden()
                        .frame(width: 180)
                    }
                    if links.count == 1, info?.isPlaylist != true {
                        TextField("File name", text: $options.title, prompt: Text("From the video"))
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                if lookup != nil { ProgressView().controlSize(.small) }
                Button("Preview") { fetch() }
                    .disabled(links.count != 1 || lookup != nil || model.tools.ytdlp == nil)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(downloadTitle) { download() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(links.isEmpty || model.tools.ytdlp == nil || (info?.isPlaylist == true && chosen.isEmpty))
            }
            .padding()
        }
        .frame(width: 560, height: 520)
        .onAppear {
            options = model.options
            options.formatID = ""
        }
        .onChange(of: link) { reset() }
        .onChange(of: options.audioOnly) { options.formatID = "" }
        .onDisappear { lookup?.cancel() }
    }

    private var downloadTitle: String {
        if info?.isPlaylist == true { return "Download \(chosen.count)" }
        return links.count > 1 ? "Download \(links.count)" : "Download"
    }

    @ViewBuilder private func preview(_ info: MediaInfo) -> some View {
        Section {
            HStack(spacing: 12) {
                Thumbnail(url: info.thumbnailURL, symbol: info.isPlaylist ? "list.triangle" : "film", width: 128)
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.displayTitle).font(.headline).lineLimit(3)
                    Text([info.author, info.duration.map(format(duration:)) ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .foregroundStyle(.secondary)
                }
            }
        }
        if let entries = info.entries {
            Section {
                List(Array(entries.enumerated()), id: \.offset) { index, entry in
                    Toggle(entry?.displayTitle ?? "Unavailable", isOn: Binding(
                        get: { chosen.contains(index + 1) },
                        set: { if $0 { chosen.insert(index + 1) } else { chosen.remove(index + 1) } }))
                    .disabled(entry == nil)
                }
                .frame(height: 180)
            } header: {
                HStack {
                    Text("\(entries.count) items")
                    Spacer()
                    Button(chosen.isEmpty ? "Select All" : "Select None") {
                        chosen = chosen.isEmpty ? Set(entries.indices.filter { entries[$0] != nil }.map { $0 + 1 }) : []
                    }
                    .buttonStyle(.link)
                }
            }
        }
    }

    private func reset() {
        lookup?.cancel()
        lookup = nil
        info = nil
        error = ""
        chosen = []
        options.formatID = ""
    }

    private func fetch() {
        guard let url = links.first else { return }
        reset()
        let request = options
        let tools = model.tools
        lookup = Task {
            do {
                let result = try await Engine.fetchInfo(url: url, options: request, tools: tools)
                try Task.checkCancellation()
                info = result
                if let entries = result.entries {
                    chosen = Set(entries.indices.filter { entries[$0] != nil }.map { $0 + 1 })
                }
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                self.error = error.localizedDescription
            }
            lookup = nil
        }
    }

    private func download() {
        let tasks: [DownloadTask]
        if let info, let entries = info.entries, let url = links.first {
            tasks = chosen.sorted().reversed().map { index in
                DownloadTask(url: url, kind: .media(playlistIndex: index), options: options, info: entries[index - 1])
            }
        } else {
            var single = options
            if links.count > 1 { single.title = "" }
            tasks = links.reversed().map {
                DownloadTask(url: $0, kind: .media(playlistIndex: nil), options: single, info: info)
            }
        }
        // Remember the type and quality for next time; clip, name and format ID are one-offs.
        var remembered = options
        remembered.formatID = ""
        remembered.clipStart = ""
        remembered.clipEnd = ""
        remembered.title = ""
        remembered.splitChapters = false
        model.options = remembered
        model.enqueue(tasks)
        dismiss()
    }

    private func format(duration: Double) -> String {
        Duration.seconds(duration).formatted(.time(pattern: duration >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    private func describe(_ format: MediaFormat) -> String {
        [format.height.map { "\(Int($0))p" } ?? format.note ?? "",
         format.fps.map { $0 > 30 ? "\(Int($0)) fps" : "" } ?? "",
         format.ext ?? "",
         (format.hasVideo ? format.vcodec : format.acodec)?.split(separator: ".").first.map(String.init) ?? "",
         format.size.map { Int64($0).formatted(.byteCount(style: .file)) } ?? "",
         "(\(format.formatID))"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct FormatPickers: View {
    @Binding var options: DownloadOptions

    var body: some View {
        if options.audioOnly {
            Picker("Audio format", selection: $options.audioFormat) {
                ForEach(AudioFormat.allCases, id: \.self) {
                    Text($0 == .original ? "Original" : $0.rawValue.uppercased()).tag($0)
                }
            }
        } else {
            Picker("Resolution", selection: $options.resolution) {
                ForEach(VideoResolution.allCases, id: \.self) {
                    switch $0 {
                    case .best: Text("Best available").tag($0)
                    case .smallest: Text("Smallest").tag($0)
                    default: Text("\($0.rawValue)p").tag($0)
                    }
                }
            }
            Picker("Prefer", selection: $options.videoPreset) {
                Text("Compatibility (H.264)").tag(VideoPreset.compatibility)
                Text("Quality (AV1)").tag(VideoPreset.quality)
                Text("No preference").tag(VideoPreset.unspecified)
            }
        }
    }
}
