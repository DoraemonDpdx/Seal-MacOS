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
        id: "0.2.0",
        intro: "A new Liquid Glass design, quick downloads and a history worth keeping.",
        features: [
            .init(symbol: "drop.halffull", title: "Liquid Glass Throughout",
                  text: "A new design with glass switches, sliders and controls, in light and dark."),
            .init(symbol: "square.and.arrow.up", title: "Share to Seal",
                  text: "Send a page from the share or Services menu, pick your options and download."),
            .init(symbol: "slider.horizontal.3", title: "Every Download, Your Way",
                  text: "Choose streams, subtitles, folder, speed, cookies and more for each one."),
            .init(symbol: "clock.arrow.circlepath", title: "History",
                  text: "Links, thumbnails and files, filtered by where they came from."),
            .init(symbol: "shippingbox", title: "yt-dlp Built In",
                  text: "Nothing extra to install for it, and you can update it from Settings."),
            .init(symbol: "bell.badge", title: "Notifications",
                  text: "Know when a download finishes, and jump to the file."),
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
