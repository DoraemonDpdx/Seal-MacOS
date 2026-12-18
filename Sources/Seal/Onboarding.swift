import AppKit
import SealKit
import SwiftUI

/// First run, one thing at a time: ffmpeg, the share menu, then the browsers.
struct Onboarding: View {
    let done: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var index = 0
    @State private var forward = true

    private enum Step: CaseIterable {
        case ffmpeg, share, browsers

        var symbol: String {
            switch self {
            case .ffmpeg: "film.stack"
            case .share: "square.and.arrow.up"
            case .browsers: "puzzlepiece.extension"
            }
        }
        var title: String {
            switch self {
            case .ffmpeg: "Set Up ffmpeg"
            case .share: "Add Seal to the Share Menu"
            case .browsers: "Add Seal to Your Browsers"
            }
        }
        var text: String {
            switch self {
            case .ffmpeg: "Seal uses ffmpeg to join video with sound and to convert formats."
            case .share: "Share a link from any app and pick Seal to download it."
            case .browsers: "The Seal button shows how many videos a page has and downloads them from there."
            }
        }
    }

    private var step: Step { Step.allCases[index] }
    private var last: Bool { index == Step.allCases.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Step \(index + 1) of \(Step.allCases.count)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Skip Setup", action: done).buttonStyle(.pill).keyboardShortcut(.cancelAction)
            }
            .padding(16)

            VStack(spacing: 12) {
                Image(systemName: step.symbol).font(.system(size: 34, weight: .light)).foregroundStyle(.tint)
                    .frame(width: 76, height: 76).liquidGlass(Circle())
                    .accessibilityHidden(true)
                Text(step.title).font(.system(size: 18, weight: .bold))
                Text(step.text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                ScrollView {
                    Group {
                        switch step {
                        case .ffmpeg: FFmpegStatus()
                        case .share: ShareStatus()
                        case .browsers: BrowserList()
                        }
                    }
                    .card()
                    .padding(.horizontal, 4)
                    .padding(.vertical, 8)
                }
            }
            .padding(.horizontal, 20)
            .id(index)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()

            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule().fill(item == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.18)))
                        .frame(width: item == step ? 18 : 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            .padding(.bottom, 14)

            HStack {
                Button("Back") { go(to: index - 1) }.buttonStyle(.pill).disabled(index == 0)
                Spacer()
                Button(last ? "Finish" : "Next") { last ? done() : go(to: index + 1) }
                    .buttonStyle(.pillProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: 520, height: 580)
    }

    private func go(to new: Int) {
        guard Step.allCases.indices.contains(new) else { return }
        forward = new > index
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { index = new }
    }
}

/// Whether macOS offers Seal in the share menu. It registers the extension but can leave it switched off.
struct ShareStatus: View {
    @State private var on: Bool?

    private static let id = "com.doraemondpdx.seal-macos.share"

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(on == true ? "Seal is in the share menu" : "Seal is not in the share menu yet")
                Spacer()
                if on == true {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                } else {
                    Button("Turn On") {
                        Task { _ = await Self.pluginkit(["-e", "use", "-i", Self.id]); await check() }
                    }
                    .buttonStyle(.pillProminent)
                }
            }
            Text("You can change this in System Settings → General → Login Items & Extensions → Sharing.").caption()
            Button("Open System Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.pill)
        }
        .task {
            while !Task.isCancelled {
                await check()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func check() async {
        // pluginkit marks an extension the user has switched on with a plus.
        on = await Self.pluginkit(["-m", "-i", Self.id]).hasPrefix("+")
    }

    private static func pluginkit(_ arguments: [String]) async -> String {
        let collected = Collected()
        let process = ToolProcess(executable: URL(filePath: "/usr/bin/pluginkit"), arguments: arguments, searchPath: [])
        _ = try? await process.run { line, _ in collected.add(line) }
        return collected.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
