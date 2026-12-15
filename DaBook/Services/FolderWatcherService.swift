import Foundation
import SwiftData

@MainActor
final class FolderWatcherService {
    static let shared = FolderWatcherService()

    private let fileManager = FileManager.default
    private let importer = LibraryImportService.shared

    /// Adds a user-chosen folder (Files / iCloud Drive / External) using Security-Scoped Bookmark
    @discardableResult
    func addWatchedFolder(url: URL, in modelContext: ModelContext) throws -> WatchedFolder {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let bookmarkData = try url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let folder = WatchedFolder(
            name: url.lastPathComponent,
            bookmarkData: bookmarkData
        )
        modelContext.insert(folder)
        try modelContext.save()
        return folder
    }

    /// Scans both the default Files/DaBook Documents folder and all user-chosen WatchedFolders
    @discardableResult
    func scanAllFolders(in modelContext: ModelContext) -> Int {
        var totalImported = 0

        // 1. Scan default Documents directory (exposed in iPad Files app -> On My iPad -> DaBook)
        let docsURL = importer.documentsDirectory
        totalImported += scanDirectory(
            rootURL: docsURL,
            isExternal: false,
            in: modelContext
        )

        // 2. Scan every user-chosen WatchedFolder
        let watched = (try? modelContext.fetch(FetchDescriptor<WatchedFolder>())) ?? []
        for folder in watched {
            guard let url = folder.resolvedURL() else { continue }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let count = scanDirectory(
                rootURL: url,
                isExternal: true,
                in: modelContext
            )
            folder.lastScannedAt = Date()
            totalImported += count
        }

        try? modelContext.save()
        return totalImported
    }

    private func scanDirectory(
        rootURL: URL,
        isExternal: Bool,
        in modelContext: ModelContext
    ) -> Int {
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isHiddenKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return 0
        }

        var count = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey]),
                  values.isRegularFile == true,
                  let format = BookFormat.from(url: fileURL) else {
                continue
            }

            let autoCategory = LibraryImportService.inferCategoryName(fileURL: fileURL, rootURL: rootURL)
            if isExternal {
                let fileBookmark = try? fileURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                if importer.registerBook(
                    at: fileURL,
                    relativePath: fileURL.path,
                    externalBookmark: fileBookmark,
                    format: format,
                    autoCategoryName: autoCategory,
                    in: modelContext
                ) {
                    count += 1
                }
            } else {
                let relPath = relativePath(of: fileURL, inside: rootURL)
                if importer.registerBook(
                    at: fileURL,
                    relativePath: relPath,
                    externalBookmark: nil,
                    format: format,
                    autoCategoryName: autoCategory,
                    in: modelContext
                ) {
                    count += 1
                }
            }
        }
        return count
    }

    private func relativePath(of fileURL: URL, inside rootURL: URL) -> String {
        let rootPath = rootURL.standardizedFileURL.path
        let filePath = fileURL.standardizedFileURL.path
        if filePath.hasPrefix(rootPath) {
            var rel = String(filePath.dropFirst(rootPath.count))
            if rel.hasPrefix("/") { rel.removeFirst() }
            return rel
        }
        return fileURL.lastPathComponent
    }
}
