import AppKit
import SwiftUI
import UserNotifications

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    /// Notifications need a real app bundle.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    func start() {
        center?.delegate = self
        let reveal = UNNotificationAction(identifier: "reveal", title: "Show in Finder")
        center?.setNotificationCategories([UNNotificationCategory(identifier: "finished", actions: [reveal], intentIdentifiers: [])])
    }

    func requestPermission() {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(id: String, title: String, body: String, file: String? = nil, image: URL? = nil, sound: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound { content.sound = .default }
        if let file {
            content.categoryIdentifier = "finished"
            content.userInfo = ["file": file]
        }
        if let image {
            // The system moves attachments into its own store, so hand it a copy.
            let copy = FileManager.default.temporaryDirectory.appending(path: "\(id).png")
            try? FileManager.default.removeItem(at: copy)
            if (try? FileManager.default.copyItem(at: image, to: copy)) != nil,
               let attachment = try? UNNotificationAttachment(identifier: id, url: copy) {
                content.attachments = [attachment]
            }
        }
        center?.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        if let file = response.notification.request.content.userInfo["file"] as? String {
            DispatchQueue.main.async {
                NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: file)])
            }
        }
        done()
    }
}

/// Swaps the Dock icon between the light and dark glass seals as the system theme changes. The in-app
/// Light/Dark override doesn't count: the icon follows macOS.
@MainActor
final class SystemIcon {
    static let shared = SystemIcon()
    private var observer: NSObjectProtocol?

    func start() {
        apply()
        observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                SystemIcon.shared.apply()
            }
        }
    }

    func apply() {
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        guard let url = Bundle.main.url(forResource: dark ? "Icon-Dark" : "Icon-Light", withExtension: "png"),
              let art = NSImage(contentsOf: url) else { return }
        // Dock icons keep a margin around the rounded square; the render has none.
        NSApp.applicationIconImage = NSImage(size: NSSize(width: 512, height: 512), flipped: false) { rect in
            art.draw(in: rect.insetBy(dx: 50, dy: 50))
            return true
        }
    }
}

/// The small floating window shown for quick downloads.
@MainActor
enum QuickPanel {
    private static var panel: NSPanel?

    static func show(model: AppModel, link: String) {
        panel?.close()
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 620),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.contentView = NSHostingView(rootView: DownloadForm(link: link, autoPreview: true) { [weak window] in
            window?.close()
        }
        .padding(.top, 14)
        .background(Backdrop())
        .toggleStyle(GlassSwitchStyle())
        .environment(model))
        window.center()
        panel = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
