import SealKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(ReleaseNote.seenKey) private var seen = ""
    @AppStorage("setupDone") private var onboarded = false
    @Namespace private var selection

    private enum Welcome: Int, Identifiable {
        case notes, setup
        var id: Int { rawValue }
    }

    private var welcome: Welcome? {
        seen != ReleaseNote.latest.id ? .notes : onboarded ? nil : .setup
    }

    private func dismissWelcome() {
        if welcome == .notes { seen = ReleaseNote.latest.id } else { onboarded = true }
    }

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            sidebar
            Group {
                switch model.section {
                case .downloads: DownloadsView()
                case .history: HistoryView()
                case .commands: CommandsView()
                case .settings: SettingsView()
                case .about: AboutView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Backdrop())
        .background(RoomyWindowButtons())
        .ignoresSafeArea()
        .sheet(isPresented: $model.showingNewDownload) {
            DownloadForm(link: model.draftLink, autoPreview: false) { model.showingNewDownload = false }
                .padding(.top, 8)
                .frame(width: 500, height: 560)
                .environment(model)
                .toggleStyle(GlassSwitchStyle())
        }
        .sheet(item: Binding(get: { welcome }, set: { if $0 == nil { dismissWelcome() } })) { step in
            switch step {
            case .notes: WhatsNewView(note: .latest, done: dismissWelcome)
            case .setup:
                Onboarding(done: dismissWelcome)
                    .environment(model)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let links = urls.filter { $0.scheme == "http" || $0.scheme == "https" }.map(\.absoluteString)
            model.quickDownload(links)
            return !links.isEmpty
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30)
                Text("Seal").font(.system(size: 18, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
            ForEach(AppModel.Page.allCases) { page in
                let on = model.section == page
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { model.section = page }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: page.symbol).frame(width: 18)
                            .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        Text(page.rawValue)
                        Spacer()
                        if page == .downloads, model.activeCount > 0 {
                            Text("\(model.activeCount)").font(.caption.weight(.semibold)).monospacedDigit()
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(.tint.opacity(0.25), in: Capsule())
                        }
                    }
                    .font(.system(size: 13, weight: on ? .semibold : .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .background {
                    if on {
                        Capsule().fill(.primary.opacity(0.11))
                            .overlay { Capsule().strokeBorder(.white.opacity(0.18)) }
                            .matchedGeometryEffect(id: "page", in: selection)
                    }
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
            if let release = Updater.shared.available {
                Button { model.section = .settings } label: {
                    Label("Update to \(release.version)", systemImage: "arrow.down.app").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                .padding(.bottom, 4)
            }
            Button { model.newDownload() } label: {
                Label("New Download", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pillProminent)
        }
        .padding(.horizontal, 10)
        .padding(.top, 52)
        .padding(.bottom, 12)
        .frame(width: 200)
        .liquidGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(8)
    }
}

/// The title row every page starts with.
struct PageHeader<Actions: View>: View {
    let title: String
    var subtitle = ""
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 26, weight: .bold))
                if !subtitle.isEmpty { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer()
            GlassEffectContainer(spacing: 4) { HStack(spacing: 8) { actions } }
        }
        .padding(.horizontal, 20)
        .padding(.top, 52)
        .padding(.bottom, 10)
    }
}

struct EmptyState: View {
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(.secondary)
                .frame(width: 84, height: 84)
                .liquidGlass(Circle())
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 320)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Thumbnail: View {
    var url: URL?
    var symbol = "film"
    var width: CGFloat = 112

    var body: some View {
        Color.primary.opacity(0.07)
            .overlay {
                if let url, url.isFileURL, let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: {
                        Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: width, height: width * 9 / 16)
            .clipShape(.rect(cornerRadius: 10))
    }
}

/// An empty unified toolbar makes macOS give the window its larger corners and set the close, minimize
/// and zoom buttons well inside them, as in Apple's sidebar apps.
private struct RoomyWindowButtons: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.toolbar == nil else { return }
            window.toolbar = NSToolbar(identifier: "SealMain")
            window.toolbarStyle = .unified
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
        }
    }

    func makeNSView(context: Context) -> Anchor { Anchor(frame: .zero) }
    func updateNSView(_ view: Anchor, context: Context) {}
}
