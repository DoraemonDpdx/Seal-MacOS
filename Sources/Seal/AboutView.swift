import SwiftUI

enum AppVersion {
    static let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
}

struct AboutView: View {
    @Environment(AppModel.self) private var model
    @State private var showingNotes = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "About") {
                Button("What’s New") { showingNotes = true }.buttonStyle(.pill)
            }
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 8) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 108, height: 108)
                        Text("Seal for macOS").font(.system(size: 22, weight: .bold))
                        Text("Version \(AppVersion.number) (\(AppVersion.build))").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .card(padding: 22)

                    group("Developers") {
                        person("Ayush", "Developer", "person.crop.circle.fill")
                        person("Claude", "Developer · AI by Anthropic", "sparkles")
                    }
                    group("Inspired By") {
                        link("Seal for Android", "By JunkFood02 · GPL-3.0. This Mac app is built by Ayush and Claude.",
                             "https://github.com/JunkFood02/Seal")
                    }
                    group("Built With") {
                        link("yt-dlp", "Does the downloading", "https://github.com/yt-dlp/yt-dlp")
                        link("FFmpeg", "Merges and converts", "https://ffmpeg.org")
                    }
                    group("Versions") {
                        value("Seal", "\(AppVersion.number) (\(AppVersion.build))")
                        value("yt-dlp", model.ytdlpVersion.isEmpty ? "Unknown" : model.ytdlpVersion)
                        value("macOS", ProcessInfo.processInfo.operatingSystemVersionString)
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(20)
            }
        }
        .sheet(isPresented: $showingNotes) { WhatsNewView(note: .latest) { showingNotes = false } }
    }

    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            VStack(spacing: 12) { content() }.card()
        }
    }

    private func person(_ name: String, _ role: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 30)
            VStack(alignment: .leading) {
                Text(name).font(.system(size: 13, weight: .semibold))
                Text(role).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func link(_ name: String, _ detail: String, _ address: String) -> some View {
        Link(destination: URL(string: address)!) {
            HStack {
                VStack(alignment: .leading) {
                    Text(name).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func value(_ name: String, _ text: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(text).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}
