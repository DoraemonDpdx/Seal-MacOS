import AppKit
import SealKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("tint") private var tint = Tint.graphite
    @State private var pane = Pane.general
    @State private var signingIn = false
    @State private var pastingCookies = false

    private enum Pane: CaseIterable { case general, format, network, browsers, look }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Settings") {
                GlassSegments(selection: $pane, options: [
                    (.general, "General"), (.format, "Format"), (.network, "Network"), (.browsers, "Browsers"), (.look, "Look & Feel")])
                .frame(width: 470)
            }
            ScrollView {
                VStack(spacing: 14) {
                    switch pane {
                    case .general: general
                    case .format: format
                    case .network: network
                    case .browsers: section("Browser Extensions") { BrowserList() }
                    case .look: look
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(20)
            }
        }
        .sheet(isPresented: $signingIn) { CookieLoginView().environment(model) }
        .sheet(isPresented: $pastingCookies) { CookiePasteView().environment(model) }
    }

    @ViewBuilder private var general: some View {
        @Bindable var model = model
        section("Quick Download") {
            Toggle(isOn: $model.askBeforeDownload) {
                Text("Ask before downloading")
                Text("Off: pasted and dropped links start at once with your defaults.").caption()
            }
            Text("Share a page to Seal, or choose “Download with Seal” from any app's Services menu. To see Seal in the share menu, turn it on in System Settings → General → Login Items & Extensions → Sharing.")
                .caption().frame(maxWidth: .infinity, alignment: .leading)
        }
        section("Folders") {
            folder("Video", $model.options.videoDirectory)
            folder("Audio", $model.options.audioDirectory)
            folder("Custom", $model.customFolder)
            Toggle("Subfolder for each website", isOn: $model.options.subfolderPerSite)
            Toggle("Subfolder for each playlist", isOn: $model.options.subfolderPerPlaylist)
            GlassField(prompt: "File name template", text: $model.options.outputTemplate, symbol: "textformat")
        }
        section("Queue and Privacy") {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Simultaneous downloads")
                    GlassSlider("Simultaneous downloads", value: $model.maxConcurrent, in: 1...8)
                    Text("\(model.maxConcurrent)").monospacedDigit().frame(width: 24)
                }
                Text(model.maxConcurrent == 1 ? "One download runs at a time. The rest wait their turn."
                     : "Up to \(model.maxConcurrent) downloads run at the same time. The rest wait their turn.")
                    .caption()
            }
            Toggle("Incognito by default", isOn: $model.privateMode)
            Toggle("Skip anything downloaded before", isOn: $model.options.useDownloadArchive)
        }
        section("Notifications") {
            Toggle("When a download finishes", isOn: $model.notifyFinished)
            Toggle("When a download fails", isOn: $model.notifyFailed)
            Toggle("Play a sound", isOn: $model.notificationSound)
        }
        section("Updates") { UpdateSettings() }
        section("ffmpeg") { FFmpegStatus() }
        section("Setup") {
            ShareStatus()
            Button("Run Setup Again") { UserDefaults.standard.set(false, forKey: "setupDone") }
                .buttonStyle(.pill)
        }
        section("yt-dlp") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Version \(model.ytdlpVersion.isEmpty ? "unknown" : model.ytdlpVersion)")
                    Text(model.customYtdlp.isEmpty ? "Built into Seal" : "Custom copy").caption()
                }
                Spacer()
                if model.updating { ProgressView().controlSize(.small) }
                Button("Update yt-dlp") { Task { await model.updateYtdlp() } }
                    .buttonStyle(.pillProminent).disabled(model.updating)
            }
            if !model.updateMessage.isEmpty {
                Text(model.updateMessage).font(.caption.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GlassField(prompt: "Custom yt-dlp path (optional)", text: $model.customYtdlp, symbol: "wrench")
        }
    }

    @ViewBuilder private var format: some View {
        @Bindable var model = model
        section("Defaults") {
            Toggle("Audio only", isOn: $model.options.audioOnly)
            HStack {
                Text("Quality")
                Spacer()
                GlassMenu(selection: $model.options.resolution, options: VideoResolution.allCases.map { ($0, $0.label) })
            }
            HStack {
                Text("Prefer")
                Spacer()
                GlassMenu(selection: $model.options.videoPreset, options: VideoPreset.allCases.map { ($0, $0.label) })
            }
            HStack {
                Text("Audio format")
                Spacer()
                GlassMenu(selection: $model.options.audioFormat, options: AudioFormat.allCases.map {
                    ($0, $0 == .original ? "Original" : $0.rawValue.uppercased())
                })
            }
            GlassField(prompt: "Custom sort fields (-S)", text: $model.options.sortingFields, symbol: "arrow.up.arrow.down")
        }
        section("Embedding") {
            Toggle("Metadata", isOn: $model.options.embedMetadata)
            Toggle("Thumbnail in video files", isOn: $model.options.embedThumbnail)
            Toggle("Crop audio cover art to a square", isOn: $model.options.cropArtwork)
            Toggle("Save thumbnail image", isOn: $model.options.saveThumbnail)
            Toggle("Save video as MKV", isOn: $model.options.mergeToMKV)
        }
        section("Subtitles") {
            Toggle("Download subtitles", isOn: $model.options.downloadSubtitles)
            GlassField(prompt: "Languages", text: $model.options.subtitleLanguages, symbol: "captions.bubble")
            Toggle("Include automatic captions", isOn: $model.options.autoSubtitles)
            Toggle("Embed in video files", isOn: $model.options.embedSubtitles)
        }
    }

    @ViewBuilder private var network: some View {
        @Bindable var model = model
        section("Connection") {
            NetworkOptions(options: $model.options)
            GlassField(prompt: "User agent (optional)", text: $model.options.userAgent, symbol: "person.text.rectangle")
        }
        section("Netscape Cookies") {
            Text(model.options.cookieFile.isEmpty ? "No cookies file in use."
                 : (model.options.cookieFile as NSString).abbreviatingWithTildeInPath)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button("Sign In…") { signingIn = true }.buttonStyle(.pillProminent)
                Button("Import File…", action: importCookies).buttonStyle(.pill)
                Button("Paste…") { pastingCookies = true }.buttonStyle(.pill)
                Spacer()
                if !model.options.cookieFile.isEmpty {
                    Button("Remove") { model.removeCookies() }.buttonStyle(.pill)
                }
            }
            Text("Cookies sign you in to sites. They stay on this Mac in a file only your account can read.")
                .caption().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var look: some View {
        @Bindable var model = model
        section("Appearance") {
            GlassSegments(selection: $model.appearance, options: [(.system, "System"), (.light, "Light"), (.dark, "Dark")])
        }
        section("Window Tint") {
            GlassSegments(selection: $tint, options: Tint.allCases.map { ($0, $0.rawValue.capitalized) })
        }
        section("Icon") {
            Text("The Dock icon follows your Mac's light or dark theme.").frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            VStack(spacing: 12) { content() }.card()
        }
    }

    private func folder(_ title: String, _ path: Binding<String>) -> some View {
        HStack {
            Text(title).frame(width: 56, alignment: .leading)
            Text(path.wrappedValue.isEmpty ? "Not set" : (path.wrappedValue as NSString).abbreviatingWithTildeInPath)
                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            Spacer()
            GlassIconButton("Choose \(title) folder", "folder.badge.gearshape") {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.canCreateDirectories = true
                if panel.runModal() == .OK, let url = panel.url { path.wrappedValue = url.path }
            }
        }
    }

    private func importCookies() {
        let panel = NSOpenPanel()
        panel.message = "Choose a cookies.txt in Netscape format"
        guard panel.runModal() == .OK, let url = panel.url,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        if !model.saveCookies(text) {
            let alert = NSAlert()
            alert.messageText = "That file isn't a Netscape cookies.txt"
            alert.runModal()
        }
    }
}

extension Text {
    func caption() -> some View {
        font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Whether ffmpeg is there, with a button to get it when it isn't.
struct FFmpegStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.tools.ffmpeg == nil ? "ffmpeg is not installed" : "ffmpeg is ready")
                    Text(model.tools.ffmpeg.map { ($0.path as NSString).abbreviatingWithTildeInPath }
                         ?? "Needed to merge video with audio and to convert formats.").caption()
                }
                Spacer()
                if model.installingFFmpeg { ProgressView().controlSize(.small) }
                if model.tools.ffmpeg == nil {
                    Button(model.installingFFmpeg ? "Installing…" : "Install ffmpeg") {
                        Task { await model.installFFmpeg() }
                    }
                    .buttonStyle(.pillProminent)
                    .disabled(model.installingFFmpeg)
                }
            }
            if model.tools.ffmpeg == nil {
                Text("Downloads version \(FFmpegInstaller.version) (about 57 MB) from ffmpeg.martin-riedl.de and checks it before installing.").caption()
            }
            if !model.ffmpegMessage.isEmpty { Text(model.ffmpegMessage).font(.caption).foregroundStyle(.red) }
        }
    }
}
