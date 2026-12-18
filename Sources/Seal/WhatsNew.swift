import SwiftUI

/// The notes for one update, shown once in the "What's New" sheet.
struct ReleaseNote {
    struct Feature: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { title }
    }

    /// Changes with every update; the sheet shows again when it differs from the last one closed.
    let id: String
    let intro: String
    let features: [Feature]

    static let latest = ReleaseNote(
        id: "0.3.4",
        intro: "Adding Seal to Chrome now takes four clear steps.",
        features: [
            .init(symbol: "puzzlepiece.extension", title: "A Guide for Chrome",
                  text: "Pictures show where to click, in Chrome, Edge, Brave and other Chromium browsers."),
            .init(symbol: "doc.on.clipboard", title: "Less Typing",
                  text: "Seal copies the address of the Extensions page and finds the folder for you."),
        ])

    static let seenKey = "seenReleaseNote"
}

/// Laid out like the "What's New" sheets in Apple's apps.
struct WhatsNewView: View {
    let note: ReleaseNote
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 80, height: 80)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 20)
                        .accessibilityHidden(true)
                    Text("What’s New in Seal").font(.system(size: 18, weight: .bold)).padding(.bottom, 6)
                    Text(note.intro).font(.system(size: 15)).lineSpacing(3).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 22)
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(note.features) { feature in
                            HStack(alignment: .top, spacing: 16) {
                                Image(systemName: feature.symbol)
                                    .font(.system(size: 24)).foregroundStyle(.tint)
                                    .frame(width: 32)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(feature.title).font(.system(size: 13, weight: .semibold))
                                    Text(feature.text).font(.system(size: 13)).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(.horizontal, 56)
                .padding(.top, 30)
                .padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button(action: done) { Text("Continue").frame(width: 220) }
                .buttonStyle(.pillProminent)
                .keyboardShortcut(.defaultAction)
                .padding(.vertical, 20)
        }
        .frame(width: 440, height: 560)
    }
}
