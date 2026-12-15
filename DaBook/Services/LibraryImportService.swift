import Foundation
import SwiftData

@MainActor
final class LibraryImportService {
    static let shared = LibraryImportService()

    private let fileManager = FileManager.default

    var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var managedBooksDirectory: URL {
        let url = documentsDirectory.appendingPathComponent("Books", isDirectory: true)
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    var coversCacheDirectory: URL {
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let url = caches.appendingPathComponent("Covers", isDirectory: true)
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    /// Imports files selected via "+" button (copies into Documents/Books so they remain accessible offline)
    @discardableResult
    func importPickedFiles(
        _ urls: [URL],
        into modelContext: ModelContext,
        categoryName: String? = nil
    ) -> Int {
        var importedCount = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            guard let format = BookFormat.from(url: url) else { continue }
            let destination = uniqueDestinationURL(for: url.lastPathComponent, in: managedBooksDirectory)
            do {
                try fileManager.copyItem(at: url, to: destination)
                let relativePath = "Books/\(destination.lastPathComponent)"
                if registerBook(
                    at: destination,
                    relativePath: relativePath,
                    externalBookmark: nil,
                    format: format,
                    autoCategoryName: categoryName,
                    in: modelContext
                ) {
                    importedCount += 1
                } else {
                    // Duplicate detected — remove copied file
                    try? fileManager.removeItem(at: destination)
                }
            } catch {
                continue
            }
        }
        try? modelContext.save()
        return importedCount
    }

    /// Registers an existing file in Documents or in a user-chosen WatchedFolder
    @discardableResult
    func registerBook(
        at url: URL,
        relativePath: String,
        externalBookmark: Data?,
        format: BookFormat,
        autoCategoryName: String?,
        in modelContext: ModelContext
    ) -> Bool {
        let meta = MetadataExtractor.extract(from: url, format: format)

        // Check duplicate by fileHash
        let hash = meta.fileHash
        let descriptor = FetchDescriptor<Book>(predicate: #Predicate { $0.fileHash == hash })
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
            // If file already exists, attach autoCategory if missing
            if let catName = autoCategoryName, !catName.isEmpty, let first = existing.first {
                let category = findOrCreateCategory(named: catName, isAuto: true, in: modelContext)
                if !first.categories.contains(where: { $0.id == category.id }) {
                    first.categories.append(category)
                }
            }
            return false
        }

        var coverFilename: String?
        if let coverData = meta.coverImageData {
            let filename = "\(UUID().uuidString).jpg"
            let coverURL = coversCacheDirectory.appendingPathComponent(filename)
            if (try? coverData.write(to: coverURL)) != nil {
                coverFilename = filename
            }
        }

        var categories: [BookCategory] = []
        if let catName = autoCategoryName, !catName.isEmpty {
            let cat = findOrCreateCategory(named: catName, isAuto: true, in: modelContext)
            categories.append(cat)
        }

        let book = Book(
            title: meta.title,
            author: meta.author,
            format: format,
            filePath: relativePath,
            externalBookmarkData: externalBookmark,
            fileHash: meta.fileHash,
            fileSize: meta.fileSize,
            coverPath: coverFilename,
            categories: categories
        )
        modelContext.insert(book)
        return true
    }

    func findOrCreateCategory(named name: String, isAuto: Bool, in modelContext: ModelContext) -> BookCategory {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = (try? modelContext.fetch(FetchDescriptor<BookCategory>())) ?? []
        if let existing = all.first(where: { $0.name.caseInsensitiveCompare(cleaned) == .orderedSame }) {
            return existing
        }
        let nextOrder = (all.map(\.sortOrder).max() ?? -1) + 1
        let category = BookCategory(
            name: cleaned,
            iconName: isAuto ? "folder" : "books.vertical",
            sortOrder: nextOrder,
            isAutoFromFolder: isAuto
        )
        modelContext.insert(category)
        return category
    }

    func coverURL(for book: Book) -> URL? {
        guard let coverPath = book.coverPath else { return nil }
        return coversCacheDirectory.appendingPathComponent(coverPath)
    }

    func deleteBook(_ book: Book, removeLocalFile: Bool, in modelContext: ModelContext) {
        if let coverURL = coverURL(for: book) {
            try? fileManager.removeItem(at: coverURL)
        }
        if removeLocalFile && book.externalBookmarkData == nil, let url = book.resolvedFileURL() {
            try? fileManager.removeItem(at: url)
        }
        modelContext.delete(book)
        try? modelContext.save()
    }

    /// Computes automatic category name from immediate parent subfolder relative to root directory
    static func inferCategoryName(fileURL: URL, rootURL: URL) -> String? {
        let rootComponents = rootURL.standardizedFileURL.pathComponents
        let fileComponents = fileURL.standardizedFileURL.deletingLastPathComponent().pathComponents
        guard fileComponents.count > rootComponents.count else { return nil }
        let relativeDirs = Array(fileComponents.dropFirst(rootComponents.count))
        guard let firstFolder = relativeDirs.first,
              !firstFolder.isEmpty,
              firstFolder != "Books",
              !firstFolder.hasPrefix(".") else {
            return nil
        }
        return firstFolder
    }

    private func uniqueDestinationURL(for filename: String, in directory: URL) -> URL {
        var candidate = directory.appendingPathComponent(filename)
        if !fileManager.fileExists(atPath: candidate.path) {
            return candidate
        }
        let base = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        var index = 1
        while fileManager.fileExists(atPath: candidate.path) {
            let newName = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            candidate = directory.appendingPathComponent(newName)
            index += 1
        }
        return candidate
    }
}
