import Foundation

struct TOCItem: Identifiable, Hashable {
    let id: String
    let label: String
    let target: String
    let level: Int

    init(id: String = UUID().uuidString, label: String, target: String, level: Int = 0) {
        self.id = id
        self.label = label
        self.target = target
        self.level = level
    }
}

struct SearchResultItem: Identifiable, Hashable {
    let id: String
    let label: String
    let excerpt: String
    let target: String

    init(id: String = UUID().uuidString, label: String, excerpt: String, target: String) {
        self.id = id
        self.label = label
        self.excerpt = excerpt
        self.target = target
    }
}

enum ReaderTheme: String, CaseIterable, Identifiable {
    case light
    case sepia
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Sáng"
        case .sepia: return "Giấy"
        case .dark: return "Tối"
        }
    }
}

enum ComicReadingDirection: String, CaseIterable, Identifiable {
    case leftToRight
    case rightToLeft
    case verticalScroll

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftToRight: return "Trái → Phải"
        case .rightToLeft: return "Phải → Trái (Manga)"
        case .verticalScroll: return "Cuộn dọc"
        }
    }
}
