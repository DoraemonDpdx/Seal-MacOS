import AppKit
import SafariServices

/// Safari's side of native messaging. It is sandboxed, so it only passes the link to Seal, which asks
/// before downloading.
@objc(SafariWebExtensionHandler)
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        var opened = false
        if message?["type"] as? String == "download", let link = message?["url"] as? String,
           link.hasPrefix("http://") || link.hasPrefix("https://") {
            var components = URLComponents()
            components.scheme = "seal"
            components.host = "download"
            components.queryItems = [URLQueryItem(name: "url", value: link)]
                + ["referer", "title"].compactMap { key in
                    (message?[key] as? String).map { URLQueryItem(name: key, value: $0) }
                }
            if let url = components.url { opened = NSWorkspace.shared.open(url) }
        }
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: ["ok": true, "opened": opened]]
        context.completeRequest(returningItems: [response])
    }
}
