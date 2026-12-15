import Foundation
import UIKit
import ZIPFoundation

struct ComicPageEntry: Identifiable, Hashable {
    let id: String
    let path: String
    let offset: UInt64
    let size: UInt64

    init(path: String, offset: UInt64 = 0, size: UInt64 = 0) {
        self.id = path
        self.path = path
        self.offset = offset
        self.size = size
    }
}

enum ComicArchiveError: LocalizedError {
    case unsupportedFormat(String)
    case unreadableArchive
    case emptyArchive

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            return "Định dạng truyện tranh .\(ext) cần giải nén ngoài hoặc chuyển sang .cbz để đọc trực tiếp trên iPad."
        case .unreadableArchive:
            return "Không thể đọc tệp nén truyện tranh."
        case .emptyArchive:
            return "Tệp truyện tranh không chứa hình ảnh nào."
        }
    }
}

final class ComicArchiveService {
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "heic"]

    static func isImagePath(_ path: String) -> Bool {
        let fileName = (path as NSString).lastPathComponent
        if fileName.hasPrefix(".") || path.contains("__MACOSX/") {
            return false
        }
        let ext = (fileName as NSString).pathExtension.lowercased()
        return imageExtensions.contains(ext)
    }

    static func naturalSort(_ entries: [ComicPageEntry]) -> [ComicPageEntry] {
        entries.sorted { lhs, rhs in
            lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
        }
    }

    static func listPages(at url: URL, format: BookFormat) throws -> [ComicPageEntry] {
        switch format {
        case .cbz:
            return try listZIPPages(at: url)
        case .cbt:
            return try listTARPages(at: url)
        case .cbr:
            // Some .cbr files are actually ZIP archives with renamed extension; try ZIP first.
            if let zipPages = try? listZIPPages(at: url), !zipPages.isEmpty {
                return zipPages
            }
            throw ComicArchiveError.unsupportedFormat("cbr")
        default:
            throw ComicArchiveError.unsupportedFormat(format.rawValue)
        }
    }

    static func loadImage(at url: URL, format: BookFormat, entry: ComicPageEntry) -> UIImage? {
        guard let data = loadImageData(at: url, format: format, entry: entry) else { return nil }
        return UIImage(data: data)
    }

    static func loadImageData(at url: URL, format: BookFormat, entry: ComicPageEntry) -> Data? {
        switch format {
        case .cbz, .cbr:
            guard let archive = try? Archive(url: url, accessMode: .read),
                  let zipEntry = archive[entry.path] else {
                return nil
            }
            var data = Data()
            _ = try? archive.extract(zipEntry) { chunk in
                data.append(chunk)
            }
            return data.isEmpty ? nil : data

        case .cbt:
            guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? handle.close() }
            do {
                try handle.seek(toOffset: entry.offset)
                return try handle.read(upToCount: Int(entry.size))
            } catch {
                return nil
            }

        default:
            return nil
        }
    }

    private static func listZIPPages(at url: URL) throws -> [ComicPageEntry] {
        guard let archive = try? Archive(url: url, accessMode: .read) else {
            throw ComicArchiveError.unreadableArchive
        }
        var pages: [ComicPageEntry] = []
        for entry in archive where entry.type == .file {
            if isImagePath(entry.path) {
                pages.append(ComicPageEntry(path: entry.path, size: entry.uncompressedSize))
            }
        }
        let sorted = naturalSort(pages)
        if sorted.isEmpty { throw ComicArchiveError.emptyArchive }
        return sorted
    }

    /// Lightweight POSIX ustar TAR reader for .cbt comic archives
    private static func listTARPages(at url: URL) throws -> [ComicPageEntry] {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw ComicArchiveError.unreadableArchive
        }
        defer { try? handle.close() }

        var pages: [ComicPageEntry] = []
        var offset: UInt64 = 0

        while true {
            try handle.seek(toOffset: offset)
            guard let header = try handle.read(upToCount: 512), header.count == 512 else {
                break
            }
            // Two consecutive zero blocks mark end of TAR archive
            if header.allSatisfy({ $0 == 0 }) {
                break
            }

            let nameData = header.subdata(in: 0..<100)
            let name = String(bytes: nameData.prefix(while: { $0 != 0 }), encoding: .utf8) ?? ""
            let sizeData = header.subdata(in: 124..<136)
            let sizeStr = String(bytes: sizeData.prefix(while: { $0 != 0 }), encoding: .ascii)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
            let fileSize = UInt64(sizeStr, radix: 8) ?? 0
            let typeFlag = header[156]
            let isRegularFile = (typeFlag == 0 || typeFlag == 48) // '\0' or '0'

            let dataOffset = offset + 512
            if isRegularFile && isImagePath(name) && fileSize > 0 {
                pages.append(ComicPageEntry(path: name, offset: dataOffset, size: fileSize))
            }

            let paddedSize = ((fileSize + 511) / 512) * 512
            offset = dataOffset + paddedSize
        }

        let sorted = naturalSort(pages)
        if sorted.isEmpty { throw ComicArchiveError.emptyArchive }
        return sorted
    }
}
