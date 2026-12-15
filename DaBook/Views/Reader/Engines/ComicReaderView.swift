import SwiftUI
import UIKit

struct ComicReaderView: View {
    let fileURL: URL
    let format: BookFormat
    let initialPosition: String?
    @ObservedObject var controller: ReaderController
    let onProgressUpdate: (String, Double, String) -> Void

    @State private var pages: [ComicPageEntry] = []
    @State private var currentIndex: Int = 0
    @State private var imageCache: [Int: UIImage] = [:]
    @State private var loadError: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let loadError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.yellow)
                    Text(loadError)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            } else if pages.isEmpty {
                ProgressView("Đang mở truyện...")
                    .tint(.white)
                    .foregroundStyle(.white)
            } else if controller.comicDirection == .verticalScroll {
                verticalComicReader
            } else {
                pagedComicReader
            }
        }
        .task {
            loadComicPages()
        }
        .onChange(of: currentIndex) { _, newIndex in
            reportProgress(for: newIndex)
            prefetchAround(newIndex)
        }
    }

    private var pagedComicReader: some View {
        let displayIndices: [Int] = controller.comicDirection == .rightToLeft
            ? Array((0..<pages.count).reversed())
            : Array(0..<pages.count)

        return TabView(selection: $currentIndex) {
            ForEach(displayIndices, id: \.self) { index in
                ComicPageImageView(image: imageCache[index])
                    .tag(index)
                    .onAppear { loadImage(at: index) }
                    .onTapGesture { controller.toggleChrome() }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private var verticalComicReader: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(pages.indices, id: \.self) { index in
                        ComicPageImageView(image: imageCache[index], fitWidth: true)
                            .id(index)
                            .onAppear {
                                loadImage(at: index)
                                currentIndex = index
                            }
                            .onTapGesture { controller.toggleChrome() }
                    }
                }
            }
            .onAppear {
                if currentIndex > 0 {
                    proxy.scrollTo(currentIndex, anchor: .top)
                }
            }
        }
    }

    private func loadComicPages() {
        do {
            let loaded = try ComicArchiveService.listPages(at: fileURL, format: format)
            pages = loaded
            let startIdx = min(max(0, Int(initialPosition ?? "0") ?? 0), max(0, loaded.count - 1))
            currentIndex = startIdx
            controller.tocItems = loaded.enumerated().map { idx, entry in
                TOCItem(
                    label: "Trang \(idx + 1) — \((entry.path as NSString).lastPathComponent)",
                    target: String(idx),
                    level: 0
                )
            }
            bindController()
            prefetchAround(startIdx)
            reportProgress(for: startIdx)
        } catch {
            loadError = error.localizedDescription
            controller.errorMessage = error.localizedDescription
        }
    }

    private func bindController() {
        controller.onGoToTarget = { target in
            if let idx = Int(target), idx >= 0, idx < pages.count {
                currentIndex = idx
            }
        }
        controller.onGoToFraction = { fraction in
            guard !pages.isEmpty else { return }
            currentIndex = min(pages.count - 1, max(0, Int((fraction * Double(pages.count - 1)).rounded())))
        }
        controller.onNextPage = {
            if currentIndex + 1 < pages.count { currentIndex += 1 }
        }
        controller.onPreviousPage = {
            if currentIndex > 0 { currentIndex -= 1 }
        }
        controller.onSearch = { _ in
            controller.searchResults = []
            controller.isSearching = false
        }
    }

    private func prefetchAround(_ index: Int) {
        let range = max(0, index - 2)...min(pages.count - 1, index + 3)
        for i in range {
            loadImage(at: i)
        }
        // Evict far pages to keep memory low on large comics
        for key in Array(imageCache.keys) where abs(key - index) > 8 {
            imageCache.removeValue(forKey: key)
        }
    }

    private func loadImage(at index: Int) {
        guard index >= 0, index < pages.count, imageCache[index] == nil else { return }
        let entry = pages[index]
        let url = fileURL
        let fmt = format
        DispatchQueue.global(qos: .userInitiated).async {
            let img = ComicArchiveService.loadImage(at: url, format: fmt, entry: entry)
            if let img {
                DispatchQueue.main.async {
                    imageCache[index] = img
                }
            }
        }
    }

    private func reportProgress(for index: Int) {
        guard !pages.isEmpty else { return }
        let progress = pages.count > 1 ? Double(index) / Double(pages.count - 1) : 1.0
        onProgressUpdate(String(index), progress, "Trang \(index + 1) / \(pages.count)")
    }
}

private struct ComicPageImageView: View {
    let image: UIImage?
    var fitWidth: Bool = false
    @State private var scale: CGFloat = 1.0

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fitWidth ? .fit : .fit)
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { val in scale = min(max(1.0, val), 4.0) }
                            .onEnded { _ in if scale < 1.1 { withAnimation { scale = 1.0 } } }
                    )
            } else {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity, minHeight: 360)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: fitWidth ? nil : .infinity)
    }
}
