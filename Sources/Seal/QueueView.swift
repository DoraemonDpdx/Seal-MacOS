import AppKit
import SwiftUI

struct QueueView: View {
    @Environment(AppModel.self) private var model
    @State private var logTask: DownloadTask?

    var body: some View {
        Group {
            if model.queue.isEmpty {
                ContentUnavailableView {
                    Label("No Downloads", systemImage: "arrow.down.circle")
                } description: {
                    Text("Paste a video or audio link, or drag one onto this window.")
                } actions: {
                    Button("New Download…") { model.newDownload() }
                }
            } else {
                List(model.queue) { task in
                    QueueRow(task: task, showLog: { logTask = task })
                }
                .animation(.snappy, value: model.queue.map(\.id))
            }
        }
        .toolbar {
            Button("Clear Finished", systemImage: "checklist.checked") { model.clearFinished() }
                .disabled(model.queue.allSatisfy(\.state.isActive))
                .help("Clear finished downloads")
        }
        .sheet(item: $logTask) { LogView(task: $0) }
    }
}

private struct QueueRow: View {
    @Environment(AppModel.self) private var model
    let task: DownloadTask
    let showLog: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Thumbnail(url: task.thumbnail, symbol: symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title).lineLimit(1)
                if task.state == .running {
                    if let fraction = task.fraction, fraction < 1 {
                        ProgressView(value: fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                }
                Text(status)
                    .font(.caption)
                    .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .lineLimit(2)
                    .monospacedDigit()
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
            if task.state.isActive {
                button("Cancel", "xmark.circle") { model.cancel(task) }
            } else if task.state == .finished {
                if !task.files.isEmpty {
                    button("Show in Finder", "magnifyingglass.circle") {
                        NSWorkspace.shared.activateFileViewerSelecting(task.files.map { URL(filePath: $0) })
                    }
                }
            } else {
                button("Retry", "arrow.clockwise.circle") { model.retry(task) }
            }
            button("Show Log", "text.alignleft", showLog)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(task.url, forType: .string)
            }
        }
    }

    private func button(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.title3)
            .help(title)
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

private struct LogView: View {
    @Environment(\.dismiss) private var dismiss
    let task: DownloadTask

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(task.log.isEmpty ? "No output yet." : task.log.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .defaultScrollAnchor(.bottom)
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 640, height: 420)
    }
}
