import AppKit
import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var selection = Set<HistoryItem.ID>()

    private var items: [HistoryItem] {
        search.isEmpty ? model.history : model.history.filter {
            "\($0.title) \($0.author) \($0.site)".localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        List(items, selection: $selection) { item in
            HStack(spacing: 12) {
                Thumbnail(url: item.thumbnail)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).lineLimit(2)
                    Text([item.author, item.site, item.date.formatted(date: .abbreviated, time: .shortened),
                          item.exists ? "" : "File missing"]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.vertical, 4)
        }
        .contextMenu(forSelectionType: HistoryItem.ID.self) { ids in
            let chosen = model.history.filter { ids.contains($0.id) }
            if !chosen.isEmpty {
                Button("Open") { open(chosen) }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(chosen.map { URL(filePath: $0.path) })
                }
                Button("Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(chosen.map(\.url).joined(separator: "\n"), forType: .string)
                }
                Button("Download Again…") { model.newDownload(link: chosen.map(\.url).joined(separator: "\n")) }
                Divider()
                Button("Remove from Library") { model.forget(ids) }
                Button("Move to Trash", role: .destructive) { model.trash(ids) }
            }
        } primaryAction: { ids in
            open(model.history.filter { ids.contains($0.id) })
        }
        .onDeleteCommand { model.forget(selection) }
        .searchable(text: $search, prompt: "Search downloads")
        .overlay {
            if model.history.isEmpty {
                ContentUnavailableView("Nothing Here Yet", systemImage: "square.stack",
                                       description: Text("Finished downloads are listed here."))
            } else if items.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    private func open(_ items: [HistoryItem]) {
        items.filter(\.exists).forEach { NSWorkspace.shared.open(URL(filePath: $0.path)) }
    }
}
