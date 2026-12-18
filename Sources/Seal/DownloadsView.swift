import AppKit
import SealKit
import SwiftUI

struct DownloadsView: View {
    @Environment(AppModel.self) private var model
    @State private var link = ""
    @State private var logTask: DownloadTask?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "Downloads", subtitle: model.activeCount > 0 ? "\(model.activeCount) in progress" : "") {
                if model.queue.contains(where: { !$0.state.isActive }) {
                    Button("Clear Finished") { model.clearFinished() }.buttonStyle(.pill)
                }
            }
            linkBar
            if model.tools.ffmpeg == nil {
                Label("ffmpeg is not installed, so merging and audio conversion will fail. Run “brew install ffmpeg”.",
                      systemImage: "exclamationmark.triangle")
                    .font(.callout).card(radius: 12, padding: 10).padding(.horizontal, 20).padding(.top, 8)
            }
            if model.queue.isEmpty {
                EmptyState(title: "Ready When You Are", symbol: "arrow.down.to.line",
                           message: "Paste a link above, drag one onto the window, or share a page to Seal.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(model.queue) { task in
                            QueueCard(task: task) { logTask = task }
                                .transition(.scale(scale: 0.96).combined(with: .opacity))
                        }
                    }
                    .padding(20)
                    .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.queue.map(\.id))
                }
            }
        }
        .sheet(item: $logTask) { LogView(task: $0) }
    }

    private var linkBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "link").foregroundStyle(.secondary)
            TextField("Paste a video or audio link", text: $link)
                .textFieldStyle(.plain)
                .onSubmit(submit)
            Button("Paste") { link = model.clipboardLinks.joined(separator: " ") }.buttonStyle(.pill)
            Button("Download", action: submit).buttonStyle(.pillProminent)
                .disabled(Links.extract(from: link).isEmpty)
        }
        .padding(.leading, 16)
        .padding(6)
        .liquidGlass(Capsule())
        .padding(.horizontal, 20)
    }

    private func submit() {
        let links = Links.extract(from: link)
        guard !links.isEmpty else { return }
        model.quickDownload(links)
        link = ""
    }
}

private struct QueueCard: View {
    @Environment(AppModel.self) private var model
    let task: DownloadTask
    let showLog: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Thumbnail(url: task.thumbnail, symbol: symbol)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(task.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if task.options.incognito { Image(systemName: "eye.slash").foregroundStyle(.secondary).help("Incognito") }
                }
                if task.state == .running {
                    ProgressBar(fraction: task.fraction)
                }
                Text(status)
                    .font(.caption)
                    .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .lineLimit(2).monospacedDigit().textSelection(.enabled)
            }
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 8) {
                    if task.state.isActive {
                        GlassIconButton("Cancel", "xmark") { model.cancel(task) }
                    } else if task.state == .finished {
                        if !task.files.isEmpty {
                            GlassIconButton("Show in Finder", "folder") {
                                NSWorkspace.shared.activateFileViewerSelecting(task.files.map { URL(filePath: $0) })
                            }
                        }
                    } else {
                        GlassIconButton("Retry", "arrow.clockwise") { model.retry(task) }
                    }
                    GlassIconButton("Detailed Output", "text.alignleft", action: showLog)
                }
            }
        }
        .card(padding: 12)
    }

    private var failed: Bool { if case .failed = task.state { true } else { false } }

    private var symbol: String {
        if case .command = task.kind { return "terminal" }
        return task.options.audioOnly ? "music.note" : "film"
    }

    private var status: String {
        switch task.state {
        case .queued: "Waiting"
        case .running:
            [task.fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "Preparing",
             task.speed, task.eta.isEmpty ? "" : "\(task.eta) left"]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        case .finished: task.files.isEmpty ? "Finished" : "Finished · \(URL(filePath: task.files[0]).lastPathComponent)"
        case .cancelled: "Cancelled"
        case .failed(let message): message
        }
    }
}

private struct ProgressBar: View {
    var fraction: Double?

    var body: some View {
        if let fraction, fraction < 1 {
            GeometryReader { bounds in
                Capsule().fill(.primary.opacity(0.10))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.tint).frame(width: max(6, bounds.size.width * fraction))
                    }
            }
            .frame(height: 6)
            .animation(.easeOut(duration: 0.3), value: fraction)
            .accessibilityValue(fraction.formatted(.percent))
        } else {
            ProgressView().progressViewStyle(.linear)
        }
    }
}

private struct LogView: View {
    @Environment(\.dismiss) private var dismiss
    let task: DownloadTask

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(task.log.isEmpty ? "No output yet. Turn on Detailed output for more." : task.log.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .defaultScrollAnchor(.bottom)
            HStack {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(task.log.joined(separator: "\n"), forType: .string)
                }
                .buttonStyle(.pill)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.pillProminent).keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 640, height: 420)
    }
}
