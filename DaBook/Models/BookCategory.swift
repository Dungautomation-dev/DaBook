import Foundation
import SwiftData

@Model
final class BookCategory {
    @Attribute(.unique) var id: UUID
    var name: String
    var iconName: String
    var sortOrder: Int
    var isAutoFromFolder: Bool
    var createdAt: Date

    var books: [Book]

    init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "folder",
        sortOrder: Int = 0,
        isAutoFromFolder: Bool = false,
        createdAt: Date = Date(),
        books: [Book] = []
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.sortOrder = sortOrder
        self.isAutoFromFolder = isAutoFromFolder
        self.createdAt = createdAt
        self.books = books
    }
}
