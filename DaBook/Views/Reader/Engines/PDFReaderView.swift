import PDFKit
import SwiftUI

struct PDFReaderView: UIViewRepresentable {
    let fileURL: URL
    let initialPosition: String?
    @ObservedObject var controller: ReaderController
    let onProgressUpdate: (String, Double, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.usePageViewController(false)
        pdfView.backgroundColor = backgroundColor(for: controller.readerTheme)

        if let doc = PDFDocument(url: fileURL) {
            pdfView.document = doc
            context.coordinator.document = doc
            context.coordinator.pdfView = pdfView

            // Extract TOC
            let toc = extractOutline(doc.outlineRoot, in: doc, level: 0)
            DispatchQueue.main.async {
                controller.tocItems = toc
            }

            // Restore saved page
            if let initialPosition,
               let pageIndex = Int(initialPosition),
               pageIndex >= 0,
               pageIndex < doc.pageCount,
               let page = doc.page(at: pageIndex) {
                pdfView.go(to: page)
            }
        } else {
            DispatchQueue.main.async {
                controller.errorMessage = "Không thể mở tệp PDF."
            }
        }

        // Tap gesture to toggle chrome
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
        tap.numberOfTapsRequired = 1
        pdfView.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged),
            name: .PDFViewPageChanged,
            object: pdfView
        )

        context.coordinator.bindController()
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.backgroundColor = backgroundColor(for: controller.readerTheme)
    }

    private func backgroundColor(for theme: ReaderTheme) -> UIColor {
        switch theme {
        case .light: return UIColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1)
        case .sepia: return UIColor(red: 0.95, green: 0.92, blue: 0.85, alpha: 1)
        case .dark: return UIColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1)
        }
    }

    private func extractOutline(_ outline: PDFOutline?, in doc: PDFDocument, level: Int) -> [TOCItem] {
        guard let outline else { return [] }
        var items: [TOCItem] = []
        for idx in 0..<outline.numberOfChildren {
            guard let child = outline.child(at: idx) else { continue }
            if let label = child.label, !label.isEmpty,
               let page = child.destination?.page {
                let pageIndex = doc.index(for: page)
                items.append(TOCItem(label: label, target: String(pageIndex), level: level))
            }
            if child.numberOfChildren > 0 {
                items.append(contentsOf: extractOutline(child, in: doc, level: level + 1))
            }
        }
        return items
    }

    final class Coordinator: NSObject {
        let parent: PDFReaderView
        weak var pdfView: PDFView?
        var document: PDFDocument?

        init(_ parent: PDFReaderView) {
            self.parent = parent
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        @MainActor
        func bindController() {
            parent.controller.onGoToTarget = { [weak self] target in
                guard let self, let doc = self.document, let pdfView = self.pdfView,
                      let pageIdx = Int(target), pageIdx >= 0, pageIdx < doc.pageCount,
                      let page = doc.page(at: pageIdx) else { return }
                pdfView.go(to: page)
            }

            parent.controller.onGoToFraction = { [weak self] fraction in
                guard let self, let doc = self.document, let pdfView = self.pdfView, doc.pageCount > 0 else { return }
                let idx = min(doc.pageCount - 1, max(0, Int((fraction * Double(doc.pageCount - 1)).rounded())))
                if let page = doc.page(at: idx) {
                    pdfView.go(to: page)
                }
            }

            parent.controller.onNextPage = { [weak self] in
                self?.pdfView?.goToNextPage(nil)
            }

            parent.controller.onPreviousPage = { [weak self] in
                self?.pdfView?.goToPreviousPage(nil)
            }

            parent.controller.onSearch = { [weak self] query in
                guard let self, let doc = self.document else { return }
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    DispatchQueue.main.async {
                        self.parent.controller.searchResults = []
                        self.parent.controller.isSearching = false
                    }
                    return
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    let selections = doc.findString(trimmed, withOptions: [.caseInsensitive])
                    let results: [SearchResultItem] = selections.prefix(80).compactMap { sel in
                        guard let page = sel.pages.first else { return nil }
                        let pageIdx = doc.index(for: page)
                        let extended = sel.copy() as? PDFSelection
                        extended?.extend(atStart: 30)
                        extended?.extend(atEnd: 45)
                        let excerpt = (extended?.string ?? sel.string ?? trimmed)
                            .replacingOccurrences(of: "\n", with: " ")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        return SearchResultItem(
                            label: "Trang \(pageIdx + 1)",
                            excerpt: excerpt,
                            target: String(pageIdx)
                        )
                    }
                    DispatchQueue.main.async {
                        self.parent.controller.searchResults = results
                        self.parent.controller.isSearching = false
                    }
                }
            }
        }

        @objc func handleTap() {
            DispatchQueue.main.async {
                self.parent.controller.toggleChrome()
            }
        }

        @objc func pageChanged() {
            guard let pdfView, let doc = document, let currentPage = pdfView.currentPage else { return }
            let index = doc.index(for: currentPage)
            let total = max(1, doc.pageCount)
            let progress = total > 1 ? Double(index) / Double(total - 1) : 1.0
            let label = "Trang \(index + 1) / \(total)"
            DispatchQueue.main.async {
                self.parent.onProgressUpdate(String(index), progress, label)
            }
        }
    }
}
