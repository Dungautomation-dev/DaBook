import Combine
import Foundation

@MainActor
final class ReaderController: ObservableObject {
    @Published var isChromeVisible: Bool = true
    @Published var tocItems: [TOCItem] = []
    @Published var searchResults: [SearchResultItem] = []
    @Published var isSearching: Bool = false

    @Published var currentLocation: String = ""
    @Published var currentLabel: String = ""
    @Published var progress: Double = 0
    @Published var errorMessage: String?

    @Published var readerTheme: ReaderTheme = .light
    @Published var fontSize: Int = 18
    @Published var comicDirection: ComicReadingDirection = .leftToRight

    // Command closures wired by the active reader engine
    var onGoToTarget: ((String) -> Void)?
    var onGoToFraction: ((Double) -> Void)?
    var onSearch: ((String) -> Void)?
    var onNextPage: (() -> Void)?
    var onPreviousPage: (() -> Void)?
    var onThemeChanged: ((ReaderTheme, Int) -> Void)?

    func toggleChrome() {
        isChromeVisible.toggle()
    }

    func goTo(_ target: String) {
        onGoToTarget?(target)
    }

    func seek(fraction: Double) {
        onGoToFraction?(min(max(fraction, 0), 1))
    }

    func search(_ query: String) {
        isSearching = true
        onSearch?(query)
    }

    func applyStyle(theme: ReaderTheme? = nil, fontSize: Int? = nil) {
        if let theme { self.readerTheme = theme }
        if let fontSize { self.fontSize = min(max(fontSize, 12), 34) }
        onThemeChanged?(self.readerTheme, self.fontSize)
    }
}
