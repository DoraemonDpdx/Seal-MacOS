import SealKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.servicesProvider = self
        model.applyAppearance()
        Notifier.shared.start()
        SystemIcon.shared.start()
        BrowserSetup.shared.repair()
        model.drainInbox()
        Updater.shared.start()
        // Come to the front when opened by hand; stay back when a browser only handed over a download.
        if model.queue.isEmpty { NSApp.activate() }
    }

    /// seal://download?url=… from the share extension, a bookmarklet or Shortcuts. Any web page can
    /// open such a link, so it always shows the options and never starts a download by itself.
    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(where: { $0.scheme == "seal" && $0.host() == "inbox" }) { model.drainInbox() }
        let links = urls.flatMap { url -> [String] in
            guard url.scheme == "seal", url.host() == "download",
                  let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return [] }
            return items.filter { $0.name == "url" }.flatMap { Links.extract(from: $0.value ?? "") }
        }
        for url in urls where url.scheme == "seal" && url.host() == "download" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
            if let link = value("url"),
               let stream = MediaStream.sent(url: link, referer: value("referer"), title: value("title")) {
                model.streams[link] = stream
            }
        }
        model.quickDownload(links, alwaysAsk: true)
    }

    /// The “Download with Seal” item in every app's Services menu.
    @objc func downloadWithSeal(_ pasteboard: NSPasteboard, userData: String?,
                                error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let text = [pasteboard.string(forType: .URL), pasteboard.string(forType: .string)]
            .compactMap { $0 }.joined(separator: "\n")
        model.quickDownload(Links.extract(from: text))
    }

    // Closing the window must not throw away downloads that are still going.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // Downloads run in child processes, which must not outlive the app.
    func applicationWillTerminate(_ notification: Notification) {
        model.cancelAll()
    }
}

@main
struct SealApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Seal", id: "main") {
            RootView()
                .environment(delegate.model)
                .toggleStyle(GlassSwitchStyle())
                .frame(minWidth: 900, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .restorationBehavior(.disabled)
        .defaultSize(width: 1040, height: 700)
        .handlesExternalEvents(matching: [])
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Download…") { delegate.model.newDownload() }
                    .keyboardShortcut("n")
                Button("Quick Download from Clipboard") { delegate.model.quickDownload(delegate.model.clipboardLinks) }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    delegate.model.section = .settings
                    Task { await Updater.shared.check() }
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { delegate.model.section = .settings }
                    .keyboardShortcut(",")
            }
        }

        MenuBarExtra("Seal", systemImage: "arrow.down.circle") {
            MenuBarItems(model: delegate.model)
        }
    }
}

private struct MenuBarItems: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.activeCount > 0 { Text("\(model.activeCount) downloading") }
        Button("Quick Download from Clipboard") { model.quickDownload(model.clipboardLinks) }
        Button("Open Seal") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Divider()
        Button("Quit Seal") { NSApp.terminate(nil) }
    }
}
