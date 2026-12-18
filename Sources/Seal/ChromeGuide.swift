import AppKit
import SealKit
import SwiftUI

/// Walks through loading Seal's extension into Chrome or another Chromium browser, one screen at a
/// time. The pictures are drawn, like the Safari ones.
struct ChromeGuide: View {
    let browser: Browser
    let app: URL
    let done: () -> Void
    private let setup = BrowserSetup.shared

    @State private var index = 0
    @State private var forward = true
    @State private var copied = false
    @State private var problem: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable { case page, developer, load, pin }

    private var step: Step { Step.allCases[index] }
    private var last: Bool { index == Step.allCases.count - 1 }
    private var edge: Bool { browser.id.hasPrefix("com.microsoft.edgemac") }
    private var address: String { edge ? "edge://extensions" : "chrome://extensions" }

    private var title: String {
        switch step {
        case .page: "Open the Extensions Page"
        case .developer: "Turn On Developer Mode"
        case .load: "Add the Seal Folder"
        case .pin: "Pin Seal to the Toolbar"
        }
    }

    private var text: String {
        switch step {
        case .page: "In \(browser.name), paste \(address) into the address bar and press Return."
        case .developer: "Switch on “Developer mode” \(edge ? "in the sidebar on the left" : "in the top right corner")."
        case .load: "Press Show Folder, then drag the “chromium” folder onto the Extensions page. You can also press “Load unpacked” and pick it."
        case .pin: "Click the puzzle piece next to the address bar, then the pin beside Seal."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Step \(index + 1) of \(Step.allCases.count)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: done).buttonStyle(.pill).keyboardShortcut(.cancelAction)
            }
            .padding(16)

            VStack(spacing: 14) {
                ChromePicture(step: step.rawValue, address: address)
                    .frame(height: 270)
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 18, weight: .bold))
                Text(text).font(.system(size: 13)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let problem {
                    Text(problem).caption().multilineTextAlignment(.center)
                } else if step == .load {
                    Text("Keep the folder where it is. \(browser.name) loads Seal from there.").caption()
                } else if step == .pin && setup.connected.contains(browser.id) {
                    Label("\(browser.name) is connected", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green)
                }
            }
            .padding(.horizontal, 32)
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
                action.buttonStyle(.pill)
                Spacer()
                Button(last ? "Done" : "Next") { last ? done() : go(to: index + 1) }
                    .buttonStyle(.pillProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: 520, height: 560)
        .task {
            do { try setup.prepare(browser) }
            catch { problem = "Couldn't prepare the extension: \(error.localizedDescription)" }
            while !Task.isCancelled {
                setup.refresh()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    @ViewBuilder private var action: some View {
        switch step {
        case .page:
            // Browsers don't let another app open their own pages, so the address is copied instead.
            Button(copied ? "Address Copied" : "Copy Address and Open") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(address, forType: .string)
                copied = true
                setup.open(app)
            }
        case .load:
            Button("Show Folder") {
                NSWorkspace.shared.activateFileViewerSelecting([setup.folder(for: .chromium)])
            }
        default:
            Button("Open \(browser.name)") { setup.open(app) }
        }
    }

    private func go(to new: Int) {
        guard Step.allCases.indices.contains(new) else { return }
        forward = new > index
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { index = new }
    }
}

/// A simplified drawing of the part of the browser each step is about, with the thing to use ringed.
private struct ChromePicture: View {
    let step: Int
    let address: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 8, height: 8) }
                Spacer()
            }
            .padding(10)
            HStack(spacing: 10) {
                Image(systemName: "chevron.left"); Image(systemName: "chevron.right").foregroundStyle(.secondary)
                Group {
                    if step == 0 { Text(address).padding(.horizontal, 10).padding(.vertical, 4).ringed() }
                    else { Text(step == 3 ? "example.com" : address).foregroundStyle(.secondary).padding(.vertical, 5) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .background(.primary.opacity(0.08), in: Capsule())
                if step == 3 {
                    Image(systemName: "puzzlepiece.extension.fill").padding(5).ringed()
                }
            }
            .padding(.horizontal, 16)
            Divider().padding(.top, 8)
            page
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.14)) }
    }

    @ViewBuilder private var page: some View {
        if step == 3 {
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Extensions").fontWeight(.semibold)
                    HStack(spacing: 8) {
                        icon
                        Text("Seal")
                        Spacer()
                        Image(systemName: "pin.fill").padding(5).ringed()
                    }
                }
                .padding(12)
                .frame(width: 210)
                .background(.regularMaterial, in: .rect(cornerRadius: 10))
            }
            .padding(16)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Extensions").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    HStack(spacing: 6) {
                        Text("Developer mode")
                        Capsule().fill(step > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.2)))
                            .frame(width: 28, height: 16)
                            .overlay(alignment: step > 0 ? .trailing : .leading) {
                                Circle().fill(.white).padding(2)
                            }
                    }
                    .padding(6)
                    .overlay { if step == 1 { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2.5) } }
                }
                if step == 2 {
                    HStack(spacing: 8) {
                        Text("Load unpacked").padding(.horizontal, 10).padding(.vertical, 5).ringed()
                        Text("Pack extension").foregroundStyle(.secondary)
                    }
                    HStack(spacing: 14) {
                        VStack(spacing: 2) {
                            Image(systemName: "folder.fill").font(.system(size: 34)).foregroundStyle(.tint)
                            Text("chromium")
                        }
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        Text("Drop here").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 62)
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(.tint, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            }
                    }
                }
            }
            .padding(16)
        }
    }

    private var icon: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22)
    }
}
