import Cocoa
import UniformTypeIdentifiers

/// The "Seal" item in the share menu. It hands the link to the app, which shows the download options.
@objc(ShareViewController)
final class ShareViewController: NSViewController {
    override func loadView() { view = NSView(frame: .zero) }

    override func viewDidAppear() {
        super.viewDidAppear()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let text = items.compactMap { $0.attributedContentText?.string }
        Task { @MainActor in
            var found = text
            for provider in providers {
                if provider.canLoadObject(ofClass: URL.self), let url = await load(URL.self, from: provider) {
                    found.insert(url.absoluteString, at: 0)
                }
                if provider.canLoadObject(ofClass: String.self), let string = await load(String.self, from: provider) {
                    found.append(string)
                }
            }
            send(found.lazy.compactMap(Self.webLink).first)
        }
    }

    private func load<T: _ObjectiveCBridgeable>(_ type: T.Type, from provider: NSItemProvider) async -> T?
    where T._ObjectiveCType: NSItemProviderReading {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { value, _ in continuation.resume(returning: value) }
        }
    }

    /// The first web address in a piece of text, such as a chat message.
    private static func webLink(in text: String) -> String? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let matches = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        return matches.compactMap(\.url).first { $0.scheme == "http" || $0.scheme == "https" }?.absoluteString
    }

    private func send(_ link: String?) {
        guard let link else {
            let alert = NSAlert()
            alert.messageText = "No link to download"
            alert.informativeText = "Seal downloads from web links, and there wasn't one in what you shared."
            alert.runModal()
            extensionContext?.completeRequest(returningItems: nil)
            return
        }
        var components = URLComponents()
        components.scheme = "seal"
        components.host = "download"
        components.queryItems = [URLQueryItem(name: "url", value: link)]
        if let url = components.url { NSWorkspace.shared.open(url) }
        extensionContext?.completeRequest(returningItems: nil)
    }
}
