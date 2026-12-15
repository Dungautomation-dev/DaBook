import Foundation
import SwiftData

@Model
final class Book {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    var formatRaw: String
    /// Relative path inside Documents (e.g. "Books/..." or "Folder/...") or absolute path for external files
    var filePath: String
    /// Security-scoped bookmark data when book lives inside a user-chosen external folder
    var externalBookmarkData: Data?
    var fileHash: String
    var fileSize: Int64
    var coverPath: String?
    var progress: Double
    var lastPosition: String?
    var addedAt: Date
    var lastOpenedAt: Date?

    @Relationship(inverse: \BookCategory.books)
    var categories: [BookCategory]

    @Relationship(deleteRule: .cascade, inverse: \Bookmark.book)
    var bookmarks: [Bookmark]

    var format: BookFormat {
        get { BookFormat(rawValue: formatRaw) ?? .epub }
        set { formatRaw = newValue.rawValue }
    }

    var progressPercentage: Int {
        Int((min(max(progress, 0), 1) * 100).rounded())
    }

    init(
        id: UUID = UUID(),
        title: String,
        author: String = "",
        format: BookFormat,
        filePath: String,
        externalBookmarkData: Data? = nil,
        fileHash: String,
        fileSize: Int64 = 0,
        coverPath: String? = nil,
        progress: Double = 0,
        lastPosition: String? = nil,
        addedAt: Date = Date(),
        lastOpenedAt: Date? = nil,
        categories: [BookCategory] = [],
        bookmarks: [Bookmark] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.formatRaw = format.rawValue
        self.filePath = filePath
        self.externalBookmarkData = externalBookmarkData
        self.fileHash = fileHash
        self.fileSize = fileSize
        self.coverPath = coverPath
        self.progress = progress
        self.lastPosition = lastPosition
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
        self.categories = categories
        self.bookmarks = bookmarks
    }

    func resolvedFileURL() -> URL? {
        if let bookmarkData = externalBookmarkData {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                return url
            }
        }
        if filePath.hasPrefix("/") {
            return URL(fileURLWithPath: filePath)
        }
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return docs.appendingPathComponent(filePath)
    }
}
