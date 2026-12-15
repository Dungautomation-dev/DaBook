import SwiftUI
import WebKit

struct FoliateReaderView: UIViewRepresentable {
    let fileURL: URL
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
        webView.scrollView.isScrollEnabled = false
        context.coordinator.webView = webView
        context.coordinator.bindController()

        if let readerURL = Bundle.main.url(forResource: "reader", withExtension: "html", subdirectory: "ReaderWeb") {
            webView.loadFileURL(readerURL, allowingReadAccessTo: readerURL.deletingLastPathComponent())
        } else {
            DispatchQueue.main.async {
                controller.errorMessage = "Không tìm thấy gói tài nguyên trình đọc offline ReaderWeb."
            }
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "dabook")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let parent: FoliateReaderView
        weak var webView: WKWebView?
        private var hasOpened = false

        init(_ parent: FoliateReaderView) {
            self.parent = parent
        }

        @MainActor
        func bindController() {
            parent.controller.onGoToTarget = { [weak self] target in
                let escaped = Self.jsString(target)
                self?.webView?.evaluateJavaScript("window.DaBook?.goTo(\(escaped))")
            }
            parent.controller.onGoToFraction = { [weak self] fraction in
                self?.webView?.evaluateJavaScript("window.DaBook?.goToFraction(\(fraction))")
            }
            parent.controller.onNextPage = { [weak self] in
                self?.webView?.evaluateJavaScript("window.DaBook?.next()")
            }
            parent.controller.onPreviousPage = { [weak self] in
                self?.webView?.evaluateJavaScript("window.DaBook?.prev()")
            }
            parent.controller.onSearch = { [weak self] query in
                let escaped = Self.jsString(query)
                self?.webView?.evaluateJavaScript("window.DaBook?.search(\(escaped))")
            }
            parent.controller.onThemeChanged = { [weak self] theme, fontSize in
                self?.webView?.evaluateJavaScript("window.DaBook?.applyTheme('\(theme.rawValue)', \(fontSize))")
            }
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any],
                  let type = body["type"] as? String else { return }

            switch type {
            case "bridgeLoaded":
                guard !hasOpened else { return }
                hasOpened = true
                openBookInWebView()

            case "ready":
                if let rawTOC = body["toc"] as? [[String: Any]] {
                    let toc = rawTOC.map { item in
                        TOCItem(
                            label: (item["label"] as? String) ?? "",
                            target: (item["href"] as? String) ?? "",
                            level: (item["level"] as? Int) ?? 0
                        )
                    }.filter { !$0.label.isEmpty }
                    DispatchQueue.main.async {
                        self.parent.controller.tocItems = toc
                    }
                }

            case "relocate":
                let cfi = (body["cfi"] as? String) ?? ""
                let fraction = (body["fraction"] as? Double) ?? 0
                let label = (body["label"] as? String) ?? ""
                DispatchQueue.main.async {
                    let displayLabel = label.isEmpty ? "\(Int((fraction * 100).rounded()))%" : label
                    self.parent.onProgressUpdate(cfi, fraction, displayLabel)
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
                DispatchQueue.main.async {
                    self.parent.controller.toggleChrome()
                }

            case "error":
                let msg = (body["message"] as? String) ?? "Không thể mở sách."
                DispatchQueue.main.async {
                    self.parent.controller.errorMessage = msg
                }

            default:
                break
            }
        }

        @MainActor
        private func openBookInWebView() {
            let url = parent.fileURL
            let initialPos = parent.initialPosition ?? ""
            let theme = parent.controller.readerTheme.rawValue
            let fontSize = parent.controller.fontSize

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let data = try? Data(contentsOf: url) else {
                    DispatchQueue.main.async {
                        self?.parent.controller.errorMessage = "Không thể đọc dữ liệu tệp sách."
                    }
                    return
                }
                let base64 = data.base64EncodedString()
                let js = "window.DaBook?.openFromBase64(\(Self.jsString(base64)), \(Self.jsString(url.lastPathComponent)), \(Self.jsString(initialPos)), '\(theme)', \(fontSize))"
                DispatchQueue.main.async {
                    self?.webView?.evaluateJavaScript(js)
                }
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
