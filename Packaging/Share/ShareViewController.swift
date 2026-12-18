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
        let text = items.compactMap { $0.attributedContentText?.string }.joined(separator: " ")

        if let provider = providers.first(where: { $0.canLoadObject(ofClass: URL.self) }) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async { self.send(url?.absoluteString ?? text) }
            }
        } else if let provider = providers.first(where: { $0.canLoadObject(ofClass: String.self) }) {
            _ = provider.loadObject(ofClass: String.self) { value, _ in
                DispatchQueue.main.async { self.send(value ?? text) }
            }
        } else {
            send(text)
        }
    }

    private func send(_ link: String) {
        var components = URLComponents()
        components.scheme = "seal"
        components.host = "download"
        components.queryItems = [URLQueryItem(name: "url", value: link)]
        if !link.isEmpty, let url = components.url { NSWorkspace.shared.open(url) }
        extensionContext?.completeRequest(returningItems: nil)
    }
}
