import SwiftUI
import WebKit

struct ReflowableDocReaderView: UIViewRepresentable {
    let fileURL: URL
    let format: BookFormat
    let initialPosition: String?
    @ObservedObject var controller: ReaderController
    let onProgressUpdate: (String, Double, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "dabook")
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        context.coordinator.webView = webView
        context.coordinator.bindController()

        if let url = Bundle.main.url(forResource: "reflowable", withExtension: "html", subdirectory: "ReaderWeb") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "dabook")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let parent: ReflowableDocReaderView
        weak var webView: WKWebView?
        private var hasOpened = false

        init(_ parent: ReflowableDocReaderView) {
            self.parent = parent
        }

        @MainActor
        func bindController() {
            parent.controller.onGoToTarget = { [weak self] target in
                let escaped = Self.jsString(target)
                self?.webView?.evaluateJavaScript("window.DaBookDoc?.goTo(\(escaped))")
            }
            parent.controller.onGoToFraction = { [weak self] fraction in
                self?.webView?.evaluateJavaScript("window.DaBookDoc?.goTo(\(fraction))")
            }
            parent.controller.onSearch = { [weak self] query in
                let escaped = Self.jsString(query)
                self?.webView?.evaluateJavaScript("window.DaBookDoc?.search(\(escaped))")
            }
            parent.controller.onThemeChanged = { [weak self] theme, fontSize in
                self?.webView?.evaluateJavaScript("window.DaBookDoc?.applyTheme('\(theme.rawValue)', \(fontSize))")
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }

            switch type {
            case "bridgeLoaded":
                guard !hasOpened else { return }
                hasOpened = true
                let url = parent.fileURL
                let format = parent.format
                let initial = parent.initialPosition ?? "0"
                let theme = parent.controller.readerTheme.rawValue
                let fontSize = parent.controller.fontSize

                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let html = (try? ReflowableConverter.toHTML(from: url, format: format)) ?? "<p>Không thể đọc tệp.</p>"
                    let base64 = Data(html.utf8).base64EncodedString()
                    let js = "window.DaBookDoc?.loadHTML(\(Self.jsString(base64)), \(Self.jsString(initial)), '\(theme)', \(fontSize))"
                    DispatchQueue.main.async {
                        self?.webView?.evaluateJavaScript(js)
                    }
                }

            case "ready":
                if let rawTOC = body["toc"] as? [[String: Any]] {
                    let toc = rawTOC.map { item in
                        TOCItem(
                            label: (item["label"] as? String) ?? "",
                            target: (item["href"] as? String) ?? "",
                            level: (item["level"] as? Int) ?? 0
                        )
                    }
                    DispatchQueue.main.async { self.parent.controller.tocItems = toc }
                }

            case "relocate":
                let cfi = (body["cfi"] as? String) ?? "0"
                let fraction = (body["fraction"] as? Double) ?? 0
                let label = (body["label"] as? String) ?? ""
                DispatchQueue.main.async {
                    self.parent.onProgressUpdate(cfi, fraction, label)
                }

            case "searchResults":
                let rawResults = (body["results"] as? [[String: Any]]) ?? []
                let mapped = rawResults.map { r in
                    SearchResultItem(
                        label: (r["label"] as? String) ?? "Kết quả",
                        excerpt: (r["excerpt"] as? String) ?? "",
                        target: (r["cfi"] as? String) ?? ""
                    )
                }
                DispatchQueue.main.async {
                    self.parent.controller.searchResults = mapped
                    self.parent.controller.isSearching = false
                }

            case "toggleChrome":
                DispatchQueue.main.async { self.parent.controller.toggleChrome() }

            default:
                break
            }
        }

        private static func jsString(_ value: String) -> String {
            if let data = try? JSONSerialization.data(withJSONObject: [value]),
               let json = String(data: data, encoding: .utf8),
               json.count >= 2 {
                return String(json.dropFirst().dropLast())
            }
            return "\"\""
        }
    }
}
