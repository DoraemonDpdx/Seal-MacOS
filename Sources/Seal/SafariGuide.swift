import AppKit
import Security
import SwiftUI

/// Walks through turning Seal on in Safari, one screen at a time. The pictures are drawn rather than
/// captured, so they suit light and dark and show nothing from anyone's own Safari.
struct SafariGuide: View {
    let done: () -> Void
    private let setup = BrowserSetup.shared

    @State private var index = 0
    @State private var forward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable {
        case settings, advanced, unsigned, extensions, websites

        var title: String {
            switch self {
            case .settings: "Open Safari’s Settings"
            case .advanced: "Turn On Developer Features"
            case .unsigned: "Allow Unsigned Extensions"
            case .extensions: "Add Seal"
            case .websites: "Let Seal See Videos"
            }
        }

        var text: String {
            switch self {
            case .settings: "In Safari, choose Safari → Settings in the menu bar, or press ⌘ and comma."
            case .advanced: "Click the Advanced tab, then tick “Show features for web developers” at the bottom."
            case .unsigned: "Click the new Developer tab and tick “Allow unsigned extensions”. Enter your Mac password if asked."
            case .extensions: "Click the Extensions tab and tick Seal in the list on the left."
            case .websites: "Click the Seal button in Safari’s toolbar and choose Always Allow on Every Website."
            }
        }

        var note: String? {
            self == .unsigned ? "Safari turns this off each time it quits, so tick it again after restarting Safari." : nil
        }
    }

    private var step: Step { Step.allCases[index] }
    private var last: Bool { index == Step.allCases.count - 1 }

    /// A copy signed with an Apple certificate is listed by Safari without the developer steps.
    private static let signed: Bool = {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return false }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] != nil
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Step \(index + 1) of \(Step.allCases.count)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: done).buttonStyle(.pill).keyboardShortcut(.cancelAction)
            }
            .padding(16)

            VStack(spacing: 14) {
                SafariPicture(step: step.rawValue)
                    .frame(height: 270)
                    .accessibilityHidden(true)
                Text(step.title).font(.system(size: 18, weight: .bold))
                Text(step.text).font(.system(size: 13)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = step.note {
                    Text(note).caption().multilineTextAlignment(.center)
                }
                if Self.signed && index == 0 {
                    VStack(spacing: 6) {
                        Text("This copy of Seal is signed, so you can go straight to adding it.").caption()
                        Button("Skip to Step \(Step.extensions.rawValue + 1)") { go(to: Step.extensions.rawValue) }
                            .buttonStyle(.pill)
                    }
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
                Button(step == .extensions ? "Open Safari Extensions" : "Open Safari") {
                    step == .extensions ? setup.openSafariExtensions() : setup.openSafari()
                }
                .buttonStyle(.pill)
                Spacer()
                Button(last ? "Done" : "Next") { last ? done() : go(to: index + 1) }
                    .buttonStyle(.pillProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 16)
        }
        .frame(width: 520, height: 560)
    }

    private func go(to new: Int) {
        guard Step.allCases.indices.contains(new) else { return }
        forward = new > index
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { index = new }
    }
}

/// A simplified drawing of the part of Safari each step is about, with the thing to click ringed.
private struct SafariPicture: View {
    let step: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 8, height: 8) }
                Spacer()
            }
            .padding(10)
            switch step {
            case 0: menu
            case 1: settings("Advanced") { advanced }
            case 2: settings("Developer") { developer }
            case 3: settings("Extensions") { extensionList }
            default: toolbar
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.14)) }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Image(systemName: "apple.logo")
                Text("Safari").fontWeight(.bold).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.primary.opacity(0.14), in: .rect(cornerRadius: 5))
                ForEach(["File", "Edit", "View", "History"], id: \.self) { Text($0) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("About Safari").padding(.horizontal, 8)
                Divider()
                HStack { Text("Settings…"); Spacer(); Text("⌘ ,").foregroundStyle(.secondary) }
                    .padding(.horizontal, 8).padding(.vertical, 4).ringed()
                Divider()
                Text("Privacy Report…").padding(.horizontal, 8)
                Text("Hide Safari").padding(.horizontal, 8)
            }
            .padding(8)
            .frame(width: 200)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
            .padding(.leading, 24)
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
    }

    private func settings(_ chosen: String, @ViewBuilder content: () -> some View) -> some View {
        let tabs = [("General", "gearshape"), ("Tabs", "square.on.square"), ("Privacy", "hand.raised"),
                    ("Websites", "globe"), ("Extensions", "puzzlepiece.extension"),
                    ("Advanced", "gearshape.2"), ("Developer", "hammer")]
        return VStack(spacing: 14) {
            HStack(spacing: 2) {
                // The Developer tab only exists once the step before it is done.
                ForEach(tabs.filter { step > 1 || $0.0 != "Developer" }, id: \.0) { name, symbol in
                    VStack(spacing: 3) {
                        Image(systemName: symbol).font(.system(size: 15)).frame(height: 18)
                        Text(name).font(.system(size: 9))
                    }
                    .foregroundStyle(name == chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 58, height: 42)
                    .background(.primary.opacity(name == chosen ? 0.10 : 0), in: .rect(cornerRadius: 8))
                    .overlay {
                        if name == chosen { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2) }
                    }
                }
            }
            Divider()
            content().font(.system(size: 12))
        }
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 10) {
            tick("Show full website address", on: false)
            tick("Press Tab to highlight each item", on: false)
            Divider()
            tick("Show features for web developers", on: true).padding(8).ringed()
        }
        .padding(.horizontal, 40)
    }

    private var developer: some View {
        VStack(alignment: .leading, spacing: 10) {
            tick("Allow remote automation", on: false)
            tick("Allow JavaScript from Apple Events", on: false)
            Divider()
            tick("Allow unsigned extensions", on: true).padding(8).ringed()
        }
        .padding(.horizontal, 40)
    }

    private var extensionList: some View {
        HStack(alignment: .top, spacing: 14) {
            HStack(spacing: 8) {
                box(true)
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24)
                Text("Seal")
                Spacer(minLength: 0)
            }
            .padding(8).ringed()
            .frame(width: 140)
            VStack(alignment: .leading, spacing: 4) {
                Text("Seal").fontWeight(.semibold)
                Text("Download the video on this page with Seal for macOS.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
    }

    private var toolbar: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "chevron.left"); Image(systemName: "chevron.right").foregroundStyle(.secondary)
                Text("example.com").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(.primary.opacity(0.08), in: Capsule())
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 22, height: 22).padding(4).ringed()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Allow “Seal” to access websites?").fontWeight(.semibold)
                Text("Always Allow on Every Website").padding(.horizontal, 10).padding(.vertical, 5).ringed()
                Text("Allow for One Day").foregroundStyle(.secondary).padding(.horizontal, 10)
            }
            .padding(12)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
        }
        .font(.system(size: 12))
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    private func box(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.square.fill" : "square")
            .font(.system(size: 14))
            .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }

    private func tick(_ label: String, on: Bool) -> some View {
        HStack(spacing: 8) { box(on); Text(label) }
    }
}

extension View {
    /// Marks the thing to click in a guide's picture.
    func ringed() -> some View {
        overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 2.5) }
    }
}
