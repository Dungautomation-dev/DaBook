import SwiftData
import SwiftUI

struct ReaderContainerView: View {
    let book: Book

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @StateObject private var controller = ReaderController()

    @State private var isTOCPresented = false
    @State private var isSearchPresented = false
    @State private var isBookmarksPresented = false
    @State private var isSettingsPresented = false
    @State private var sliderValue: Double = 0
    @State private var isScrubbing = false
    @State private var resolvedURL: URL?
    @State private var isSecurityScoped = false

    var body: some View {
        ZStack {
            readerBackground
                .ignoresSafeArea()

            if let fileURL = resolvedURL {
                activeEngineView(fileURL: fileURL)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                ContentUnavailableView(
                    "Không tìm thấy tệp sách",
                    systemImage: "doc.questionmark",
                    description: Text("Tệp có thể đã bị di chuyển hoặc xóa khỏi thư mục gốc.")
                )
            }

            if controller.isChromeVisible {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    bottomBar
                }
                .transition(.opacity.animation(.easeInOut(duration: 0.2)))
            }
        }
        .statusBarHidden(!controller.isChromeVisible)
        .onAppear {
            controller.readerTheme = (colorScheme == .dark) ? .dark : .light
            controller.progress = book.progress
            controller.currentLocation = book.lastPosition ?? ""
            sliderValue = book.progress

            if let url = book.resolvedFileURL() {
                isSecurityScoped = url.startAccessingSecurityScopedResource()
                resolvedURL = url
            }
        }
        .onDisappear {
            if isSecurityScoped, let url = resolvedURL {
                url.stopAccessingSecurityScopedResource()
            }
            try? modelContext.save()
        }
        .sheet(isPresented: $isTOCPresented) {
            TOCSheetView(items: controller.tocItems) { item in
                controller.goTo(item.target)
            }
        }
        .sheet(isPresented: $isSearchPresented) {
            SearchSheetView(controller: controller) { result in
                controller.goTo(result.target)
            }
        }
        .sheet(isPresented: $isBookmarksPresented) {
            BookmarksSheetView(
                book: book,
                currentLocation: controller.currentLocation,
                currentLabel: controller.currentLabel
            ) { bookmark in
                controller.goTo(bookmark.location)
            }
        }
    }

    @ViewBuilder
    private func activeEngineView(fileURL: URL) -> some View {
        switch book.format.engineKind {
        case .pdf:
            PDFReaderView(
                fileURL: fileURL,
                initialPosition: book.lastPosition,
                controller: controller,
                onProgressUpdate: handleProgressUpdate
            )
        case .comic:
            ComicReaderView(
                fileURL: fileURL,
                format: book.format,
                initialPosition: book.lastPosition,
                controller: controller,
                onProgressUpdate: handleProgressUpdate
            )
        case .foliate:
            FoliateReaderView(
                fileURL: fileURL,
                initialPosition: book.lastPosition,
                controller: controller,
                onProgressUpdate: handleProgressUpdate
            )
        case .djvu:
            DjVuReaderView(
                fileURL: fileURL,
                initialPosition: book.lastPosition,
                controller: controller,
                onProgressUpdate: handleProgressUpdate
            )
        case .reflowableDocument:
            ReflowableDocReaderView(
                fileURL: fileURL,
                format: book.format,
                initialPosition: book.lastPosition,
                controller: controller,
                onProgressUpdate: handleProgressUpdate
            )
        }
    }

    private var readerBackground: Color {
        switch controller.readerTheme {
        case .light: return Color(red: 0.980, green: 0.976, blue: 0.965)
        case .sepia: return Color(red: 0.957, green: 0.925, blue: 0.847)
        case .dark: return Color(red: 0.071, green: 0.071, blue: 0.078)
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            Button {
                try? modelContext.save()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(book.title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                if !controller.currentLabel.isEmpty {
                    Text(controller.currentLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button { isSearchPresented = true } label: {
                Image(systemName: "magnifyingglass")
                    .frame(width: 34, height: 34)
            }

            Button { isTOCPresented = true } label: {
                Image(systemName: "list.bullet")
                    .frame(width: 34, height: 34)
            }

            Button { isBookmarksPresented = true } label: {
                Image(systemName: book.bookmarks.isEmpty ? "bookmark" : "bookmark.fill")
                    .frame(width: 34, height: 34)
            }

            Button { isSettingsPresented.toggle() } label: {
                Image(systemName: "textformat.size")
                    .frame(width: 34, height: 34)
            }
            .popover(isPresented: $isSettingsPresented) {
                ReaderSettingsPopover(format: book.format, controller: controller)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                Button { controller.onPreviousPage?() } label: {
                    Image(systemName: "chevron.left")
                }

                Slider(
                    value: $sliderValue,
                    in: 0...1,
                    onEditingChanged: { editing in
                        isScrubbing = editing
                        if !editing {
                            controller.seek(fraction: sliderValue)
                        }
                    }
                )

                Button { controller.onNextPage?() } label: {
                    Image(systemName: "chevron.right")
                }

                Text("\(Int((sliderValue * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private func handleProgressUpdate(location: String, progress: Double, label: String) {
        controller.currentLocation = location
        controller.progress = progress
        controller.currentLabel = label
        if !isScrubbing {
            sliderValue = progress
        }
        book.lastPosition = location
        book.progress = progress
        book.lastOpenedAt = Date()
    }
}
