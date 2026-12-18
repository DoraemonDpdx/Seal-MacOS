import AppKit
import SealKit
import SwiftUI

/// Looks on GitHub for a newer Seal once a day, and installs it when asked.
@MainActor @Observable
final class Updater {
    static let shared = Updater()

    private(set) var available: SealRelease?
    private(set) var checking = false
    private(set) var installing = false
    private(set) var message = ""
    var automatic = UserDefaults.standard.object(forKey: "checkForUpdates") as? Bool ?? true {
        didSet { UserDefaults.standard.set(automatic, forKey: "checkForUpdates") }
    }

    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Checks at launch and then daily, for as long as Seal runs.
    func start() {
        Task {
            while true {
                if automatic { await check(quietly: true) }
                try? await Task.sleep(for: .seconds(24 * 60 * 60))
            }
        }
    }

    func check(quietly: Bool = false) async {
        guard !checking, !installing else { return }
        checking = true
        defer { checking = false }
        do {
            let latest = try await SealRelease.latest()
            available = latest.isNewer(than: Self.current) ? latest : nil
            message = available == nil ? "Seal \(Self.current) is up to date." : ""
        } catch {
            if !quietly { message = error.localizedDescription }
        }
    }

    func install(model: AppModel) async {
        guard let release = available, !installing else { return }
        guard model.activeCount == 0 else {
            message = "Wait for your downloads to finish, then install."
            return
        }
        installing = true
        message = "Downloading Seal \(release.version)…"
        do {
            try await release.install(over: Bundle.main.bundleURL)
            // Open the new copy once this one has quit.
            let relaunch = Process()
            relaunch.executableURL = URL(filePath: "/bin/sh")
            relaunch.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"",
                                  "sh", "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath]
            try relaunch.run()
            NSApp.terminate(nil)
        } catch {
            message = error.localizedDescription
        }
        installing = false
    }
}

/// The update and GitHub rows in Settings.
struct UpdateSettings: View {
    @Environment(AppModel.self) private var model
    @State private var updater = Updater.shared

    var body: some View {
        @Bindable var updater = updater
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(updater.available.map { "Seal \($0.version) is available" } ?? "Seal \(Updater.current)")
                    if !updater.message.isEmpty { Text(updater.message).caption() }
                }
                Spacer()
                if updater.checking || updater.installing { ProgressView().controlSize(.small) }
                if updater.available == nil {
                    Button("Check Now") { Task { await updater.check() } }
                        .buttonStyle(.pill).disabled(updater.checking)
                } else {
                    Button("Install and Relaunch") { Task { await updater.install(model: model) } }
                        .buttonStyle(.pillProminent).disabled(updater.installing)
                }
            }
            if let release = updater.available { Link("See what's new on GitHub", destination: release.page) }
            Toggle("Check for updates automatically", isOn: $updater.automatic)
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GitHub")
                    Text("DoraemonDpdx/Seal-MacOS").caption()
                }
                Spacer()
                Button("Open Repository") { NSWorkspace.shared.open(SealRelease.repository) }.buttonStyle(.pill)
            }
        }
    }
}
