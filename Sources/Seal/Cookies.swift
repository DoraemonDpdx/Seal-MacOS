import SealKit
import SwiftUI
import WebKit

/// Sign in to a site in a private web view, then keep its cookies as a Netscape file for yt-dlp.
struct CookieLoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var address = "https://www.instagram.com"
    @State private var web: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return WKWebView(frame: .zero, configuration: configuration)
    }()

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                GlassField(prompt: "https://…", text: $address, symbol: "globe")
                    .onSubmit(load)
                Button("Go", action: load).buttonStyle(.pill)
            }
            WebView(web: web).clipShape(.rect(cornerRadius: 12))
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.pill)
                Spacer()
                Button("Save Cookies") {
                    web.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                        _ = model.saveCookies(NetscapeCookies.text(cookies))
                        dismiss()
                    }
                }
                .buttonStyle(.pillProminent)
            }
        }
        .padding(14)
        .frame(width: 780, height: 560)
        .onAppear(perform: load)
    }

    private func load() {
        let text = address.contains("://") ? address : "https://" + address
        guard let url = URL(string: text), url.scheme == "https" || url.scheme == "http" else { return }
        web.load(URLRequest(url: url))
    }
}

private struct WebView: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

struct CookiePasteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var invalid = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste Netscape Cookies").font(.headline)
            TextEditor(text: $text)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: 10))
            if invalid { Text("Each cookie line needs seven tab-separated fields.").font(.caption).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.pill)
                Spacer()
                Button("Save") { if model.saveCookies(text) { dismiss() } else { invalid = true } }
                    .buttonStyle(.pillProminent)
            }
        }
        .padding(16)
        .frame(width: 560, height: 360)
    }
}
