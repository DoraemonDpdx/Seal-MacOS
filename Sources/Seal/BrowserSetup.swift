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

    func openSafariExtensions() {
        Task { await Self.showSafariSettings() }
    }

    func openSafari() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") { open(app) }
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

    func prepare(_ browser: Browser) throws {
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
            case .safari, .chromium:
                return []  // Safari and Chromium browsers have their own step-by-step guides.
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

    func open(_ app: URL) {
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
    }

    /// The packaged extension, for sending to someone else.
    func package(for engine: BrowserEngine) -> URL? {
        let name = engine == .firefox ? "Seal-Firefox.xpi" : "Seal-\(engine.rawValue.capitalized).zip"
        let url = Bundle.main.resourceURL?.appending(path: name)
        return url.flatMap { files.fileExists(atPath: $0.path) ? $0 : nil }
    }
}

/// The browser whose guide is open.
private struct ChromiumTarget: Identifiable {
    let browser: Browser
    let app: URL
    var id: String { browser.id }
}

/// Every browser on this Mac with its icon, an install button and a share button.
struct BrowserList: View {
    private let setup = BrowserSetup.shared
    @State private var steps: (browser: String, lines: [String])?
    @State private var showingSafariGuide = false
    @State private var chromium: ChromiumTarget?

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
                            if browser.engine == .safari { showingSafariGuide = true; return }
                            if browser.engine == .chromium { chromium = .init(browser: browser, app: app); return }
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
        .sheet(isPresented: $showingSafariGuide) { SafariGuide { showingSafariGuide = false } }
        .sheet(item: $chromium) { target in
            ChromeGuide(browser: target.browser, app: target.app) { chromium = nil }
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
