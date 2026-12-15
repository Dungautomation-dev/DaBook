import SwiftUI
import WebKit

struct DjVuReaderView: UIViewRepresentable {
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
        context.coordinator.webView = webView
        context.coordinator.bindController()

        if let url = Bundle.main.url(forResource: "djvu-reader", withExtension: "html", subdirectory: "ReaderWeb") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "dabook")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let parent: DjVuReaderView
        weak var webView: WKWebView?
        private var hasOpened = false

        init(_ parent: DjVuReaderView) {
            self.parent = parent
        }

        @MainActor
        func bindController() {
            parent.controller.onGoToTarget = { [weak self] target in
                self?.webView?.evaluateJavaScript("window.DaBookDjVu?.goTo('\(target)')")
            }
            parent.controller.onGoToFraction = { [weak self] fraction in
                self?.webView?.evaluateJavaScript("window.DaBookDjVu?.goToFraction(\(fraction))")
            }
            parent.controller.onNextPage = { [weak self] in
                self?.webView?.evaluateJavaScript("window.DaBookDjVu?.next()")
            }
            parent.controller.onPreviousPage = { [weak self] in
                self?.webView?.evaluateJavaScript("window.DaBookDjVu?.prev()")
            }
            parent.controller.onSearch = { [weak self] _ in
                DispatchQueue.main.async {
                    self?.parent.controller.searchResults = []
                    self?.parent.controller.isSearching = false
                }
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
                let initialPage = parent.initialPosition ?? "1"
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    guard let data = try? Data(contentsOf: url) else { return }
                    let base64 = data.base64EncodedString()
                    let js = "window.DaBookDjVu?.openFromBase64(\"\(base64)\", \"\(initialPage)\")"
                    DispatchQueue.main.async {
                        self?.webView?.evaluateJavaScript(js)
                    }
                }
            case "relocate":
                let cfi = (body["cfi"] as? String) ?? "1"
                let fraction = (body["fraction"] as? Double) ?? 0
                let label = (body["label"] as? String) ?? ""
                DispatchQueue.main.async {
                    self.parent.onProgressUpdate(cfi, fraction, label)
                }
            case "toggleChrome":
                DispatchQueue.main.async { self.parent.controller.toggleChrome() }
            case "error":
                let msg = (body["message"] as? String) ?? "Lỗi mở tệp DjVu."
                DispatchQueue.main.async { self.parent.controller.errorMessage = msg }
            default:
                break
            }
        }
    }
}
