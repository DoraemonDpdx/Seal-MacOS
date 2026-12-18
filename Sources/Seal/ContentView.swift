import SealKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(AppModel.Section.allCases, selection: Binding($model.section)) { section in
                Label(section.rawValue, systemImage: section.symbol)
                    .badge(section == .queue ? model.activeCount : 0)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            Group {
                switch model.section {
                case .queue: QueueView()
                case .library: LibraryView()
                case .commands: CommandsView()
                }
            }
            .navigationTitle(model.section.rawValue)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Download", systemImage: "plus") { model.newDownload() }
                        .buttonStyle(.glassProminent)
                        .help("New Download (⌘N)")
                }
            }
        }
        .sheet(isPresented: $model.showingNewDownload) {
            NewDownloadView(link: model.draftLink)
        }
        .dropDestination(for: URL.self) { urls, _ in
            let links = urls.filter { $0.scheme == "http" || $0.scheme == "https" }
            guard !links.isEmpty else { return false }
            model.newDownload(link: links.map(\.absoluteString).joined(separator: "\n"))
            return true
        }
    }
}

struct Thumbnail: View {
    var url: URL?
    var symbol = "film"
    var width: CGFloat = 96

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
        }
        .frame(width: width, height: width * 9 / 16)
        .background(.quaternary)
        .clipShape(.rect(cornerRadius: 8))
    }
}
