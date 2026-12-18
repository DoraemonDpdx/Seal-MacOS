import AppKit
import QuickLook
import SealKit
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var source: SourceSite?
    @State private var kind = 0
    @State private var preview: URL?

    /// Always offered; other sites appear once something has been downloaded from them.
    private let pinned: [SourceSite] = [.youtube, .instagram, .pinterest, .facebook, .tiktok, .x]

    private var items: [HistoryItem] {
        model.history.filter { item in
            (source == nil || item.source == source)
                && (kind == 0 || (item.audio ?? false) == (kind == 2))
                && (search.isEmpty || "\(item.title) \(item.author) \(item.url)".localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        let counts = Dictionary(grouping: model.history, by: \.source).mapValues(\.count)
        VStack(spacing: 0) {
            PageHeader(title: "History", subtitle: "\(model.history.count) downloads") {
                GlassSegments(selection: $kind, options: [(0, "All"), (1, "Video"), (2, "Audio")]).frame(width: 210)
            }
            VStack(spacing: 10) {
                GlassField(prompt: "Search by title, creator or link", text: $search, symbol: "magnifyingglass")
                ScrollView(.horizontal) {
                    GlassEffectContainer(spacing: 4) {
                        HStack(spacing: 8) {
                            chip("All Sources", nil, model.history.count)
                            ForEach(SourceSite.allCases.filter { pinned.contains($0) || counts[$0] != nil }, id: \.self) {
                                chip($0.rawValue, $0, counts[$0] ?? 0)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(.horizontal, 20)

            if model.history.isEmpty {
                EmptyState(title: "No History Yet", symbol: "clock.arrow.circlepath",
                           message: "Finished downloads are kept here with their link, thumbnail and file.")
            } else if items.isEmpty {
                EmptyState(title: "Nothing Matches", symbol: "line.3.horizontal.decrease.circle",
                           message: "Try another source, type or search.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(items) { HistoryCard(item: $0, preview: $preview) }
                    }
                    .padding(20)
                }
            }
        }
        .quickLookPreview($preview)
    }

    private func chip(_ title: String, _ value: SourceSite?, _ count: Int) -> some View {
        let on = source == value
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { source = value }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                Text("\(count)").foregroundStyle(on ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
            }
        }
        .buttonStyle(GlassButtonStyle2(prominent: on))
    }
}

private struct HistoryCard: View {
    @Environment(AppModel.self) private var model
    let item: HistoryItem
    @Binding var preview: URL?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { if item.exists { preview = item.fileURL } } label: {
                Thumbnail(url: item.image, symbol: item.audio == true ? "music.note" : "film", width: 144)
                    .overlay {
                        Image(systemName: item.exists ? "play.fill" : "questionmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 34, height: 34)
                            .liquidGlass(Circle(), interactive: true, clear: true)
                    }
            }
            .buttonStyle(.plain)
            .help(item.exists ? "Preview the file" : "The file was moved or deleted")
            .onDrag { NSItemProvider(contentsOf: item.fileURL) ?? NSItemProvider() }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                Text([item.author, item.source == .other ? item.site : item.source.rawValue,
                      item.date.formatted(date: .abbreviated, time: .shortened), size]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if let link = URL(string: item.url) {
                    Link(item.url, destination: link).font(.caption).lineLimit(1).truncationMode(.middle)
                }
                Label(item.exists ? (item.path as NSString).abbreviatingWithTildeInPath : "File missing",
                      systemImage: item.exists ? "doc" : "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 6) {
                    GlassIconButton("Show in Finder", "folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([item.fileURL])
                    }
                    .disabled(!item.exists)
                    GlassIconButton("Download Again", "arrow.down") { model.newDownload(link: item.url) }
                    GlassIconButton("Copy Link", "link") { copy(item.url) }
                    Menu {
                        Button("Open") { NSWorkspace.shared.open(item.fileURL) }.disabled(!item.exists)
                        Button("Copy File Path") { copy(item.path) }
                        Divider()
                        Button("Remove from History") { model.forget([item.id]) }
                        Button("Move File to Trash", role: .destructive) { model.trash(item) }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold))
                            .frame(width: 30, height: 30).contentShape(Circle())
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                    .liquidGlass(Circle(), interactive: true)
                }
            }
        }
        .card(padding: 12)
    }

    private var size: String {
        let bytes = (try? item.fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        return bytes.map { Int64($0).formatted(.byteCount(style: .file)) } ?? ""
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
