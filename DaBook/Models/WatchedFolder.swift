import Foundation
import SwiftData

@Model
final class WatchedFolder {
    @Attribute(.unique) var id: UUID
    var name: String
    var bookmarkData: Data
    var addedAt: Date
    var lastScannedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        bookmarkData: Data,
        addedAt: Date = Date(),
        lastScannedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.bookmarkData = bookmarkData
        self.addedAt = addedAt
        self.lastScannedAt = lastScannedAt
    }

    func resolvedURL() -> URL? {
        var isStale = false
        return try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
    }
}
