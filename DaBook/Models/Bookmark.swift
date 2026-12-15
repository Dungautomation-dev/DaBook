import Foundation
import SwiftData

@Model
final class Bookmark {
    @Attribute(.unique) var id: UUID
    var location: String
    var label: String
    var note: String?
    var createdAt: Date

    var book: Book?

    init(
        id: UUID = UUID(),
        location: String,
        label: String,
        note: String? = nil,
        createdAt: Date = Date(),
        book: Book? = nil
    ) {
        self.id = id
        self.location = location
        self.label = label
        self.note = note
        self.createdAt = createdAt
        self.book = book
    }
}
