import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    // Closing the window must not throw away downloads that are still going.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        (model?.activeCount ?? 0) == 0
    }

    // Downloads run in child processes, which must not outlive the app.
    func applicationWillTerminate(_ notification: Notification) {
        model?.cancelAll()
    }
}

@main
struct SealApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Seal", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 720, minHeight: 580)
                .onAppear { delegate.model = model }
        }
        .defaultSize(width: 920, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Download…") { model.newDownload() }
                    .keyboardShortcut("n")
            }
        }

        Settings {
            SettingsView().environment(model)
        }
    }
}
