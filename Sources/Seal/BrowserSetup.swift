import AppKit
import SafariServices
import SealKit
import SwiftUI

/// Puts Seal's extension within a browser's reach and keeps track of which browsers are using it.
@MainActor @Observable
final class BrowserSetup {
    static let shared = BrowserSetup()
    private let files = FileManager.default
    private let extensions = AppModel.support.appending(path: "Extensions")
    private let applicationSupport = URL.applicationSupportDirectory

    private(set) var installedBrowsers: [(browser: Browser, app: URL)] = []
    private(set) var connected: Set<String> = []

    func refresh() {
        installedBrowsers = Browser.all.compactMap { browser in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.id).map { (browser, $0) }
        }
        let seen = (try? files.contentsOfDirectory(atPath: AppModel.support.appending(path: "connected").path)) ?? []
        connected.formUnion(seen)
        Task {
            if await Self.safariEnabled() { connected.insert("com.apple.Safari") }
            else { connected.remove("com.apple.Safari") }
        }
    }

    /// Safari replies off the main thread, which a completion handler written here would be checked
    /// against and crash. The async forms have no such closure.
    private nonisolated static func safariEnabled() async -> Bool {
        let state = try? await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: safariExtension)
        return state?.isEnabled == true
    }

    private nonisolated static func showSafariSettings() async {
        try? await SFSafariApplication.showPreferencesForExtension(withIdentifier: safariExtension)
    }

    private nonisolated static let safariExtension = "com.doraemondpdx.seal-macos.safari"

    /// Brings copies made by an earlier version of Seal, or for an app that has since moved, up to date.
    func repair() {
        refresh()
        for (browser, _) in installedBrowsers {
            guard let manifest = browser.hostManifestURL(applicationSupport: applicationSupport),
                  files.fileExists(atPath: manifest.path) else { continue }
            try? prepare(browser)
        }
    }

    /// The folder the browser loads the extension from. It stays put, unlike the app bundle.
    func folder(for engine: BrowserEngine) -> URL { extensions.appending(path: engine.rawValue) }

    private func prepare(_ browser: Browser) throws {
        guard let resources = Bundle.main.resourceURL,
              let bridge = Bundle.main.url(forAuxiliaryExecutable: "SealBridge"),
              let manifest = browser.hostManifestURL(applicationSupport: applicationSupport)
        else { throw CocoaError(.fileNoSuchFile) }
        let target = folder(for: browser.engine)
        try files.createDirectory(at: extensions, withIntermediateDirectories: true)
        try? files.removeItem(at: target)
        try files.copyItem(at: resources.appending(path: "Extensions/\(browser.engine.rawValue)"), to: target)
        try files.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try browser.hostManifest(bridge: bridge.path).write(to: manifest, options: .atomic)
    }

    /// Browsers don't let an app add an extension by itself, so this readies the files, opens the
    /// browser and returns the steps that are left.
    func install(_ browser: Browser, app: URL) -> [String] {
        do {
            switch browser.engine {
            case .safari:
                Task { await Self.showSafariSettings() }
                return ["In Safari Settings → Advanced, turn on “Show features for web developers”.",
                        "In the Developer tab, turn on “Allow unsigned extensions”. Safari asks again after it restarts.",
                        "Quit Safari and open it again.",
                        "In Safari Settings → Extensions, turn on Seal and allow it on websites."]
            case .chromium:
                try prepare(browser)
                open(app)
                NSWorkspace.shared.activateFileViewerSelecting([folder(for: .chromium)])
                return ["In \(browser.name), go to the address chrome://extensions.",
                        "Turn on “Developer mode” (top right).",
                        "Drag the highlighted “chromium” folder onto that page."]
            case .firefox:
                try prepare(browser)
                open(app)
                NSWorkspace.shared.activateFileViewerSelecting([folder(for: .firefox).appending(path: "manifest.json")])
                return ["In \(browser.name), go to about:debugging#/runtime/this-firefox.",
                        "Choose “Load Temporary Add-on…” and pick the highlighted manifest.json.",
                        "Firefox removes unsigned add-ons when it quits, so repeat this after a restart."]
            }
        } catch {
            return ["Couldn't prepare the extension: \(error.localizedDescription)"]
        }
    }

    private func open(_ app: URL) {
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
    }

    /// The packaged extension, for sending to someone else.
    func package(for engine: BrowserEngine) -> URL? {
        let name = engine == .firefox ? "Seal-Firefox.xpi" : "Seal-\(engine.rawValue.capitalized).zip"
        let url = Bundle.main.resourceURL?.appending(path: name)
        return url.flatMap { files.fileExists(atPath: $0.path) ? $0 : nil }
    }
}

/// Every browser on this Mac with its icon, an install button and a share button.
struct BrowserList: View {
    private let setup = BrowserSetup.shared
    @State private var steps: (browser: String, lines: [String])?

    var body: some View {
        VStack(spacing: 12) {
            ForEach(setup.installedBrowsers, id: \.browser.id) { browser, app in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                            .resizable().frame(width: 34, height: 34).accessibilityHidden(true)
                        Text(browser.name).font(.system(size: 13, weight: .semibold))
                        if setup.connected.contains(browser.id) {
                            Label("Installed", systemImage: "checkmark.circle.fill")
                                .font(.caption).foregroundStyle(.green)
                        }
                        Spacer()
                        if let package = setup.package(for: browser.engine) {
                            ShareLink(item: package) { Image(systemName: "square.and.arrow.up") }
                                .buttonStyle(.pill)
                                .help("Share the extension")
                        }
                        Button(setup.connected.contains(browser.id) ? "Reinstall" : "Install") {
                            let lines = setup.install(browser, app: app)
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                steps = (browser.id, lines)
                            }
                        }
                        .buttonStyle(.pillProminent)
                    }
                    if steps?.browser == browser.id, let lines = steps?.lines {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            Text("\(index + 1). \(line)").caption().textSelection(.enabled)
                                .padding(.leading, 44)
                        }
                    }
                }
            }
            if setup.installedBrowsers.isEmpty { Text("No supported browser found.").caption() }
        }
        .task {
            // The extension reports in as soon as the browser loads it.
            while !Task.isCancelled {
                setup.refresh()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }
}

struct BrowserOnboarding: View {
    let done: () -> Void
    private let setup = BrowserSetup.shared

    private var anyInstalled: Bool { setup.installedBrowsers.contains { setup.connected.contains($0.browser.id) } }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "puzzlepiece.extension").font(.system(size: 34, weight: .light)).foregroundStyle(.tint)
                .frame(width: 76, height: 76).liquidGlass(Circle())
                .padding(.top, 24)
                .accessibilityHidden(true)
            Text("Add Seal to Your Browsers").font(.system(size: 18, weight: .bold))
            Text("The Seal button shows how many videos a page has and downloads them from there.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            ScrollView { BrowserList().card().padding(.horizontal, 20) }
            Group {
                if anyInstalled {
                    Button(action: done) { Text("Finish").frame(width: 220) }.buttonStyle(.pillProminent)
                } else {
                    Button(action: done) { Text("Skip").frame(width: 220) }.buttonStyle(.pill)
                }
            }
            .padding(.bottom, 20)
        }
        .frame(width: 520, height: 580)
    }
}
