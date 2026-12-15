import CryptoKit
import Foundation
import PDFKit
import UIKit
import ZIPFoundation

struct ExtractedBookMetadata {
    let title: String
    let author: String
    let coverImageData: Data?
    let fileHash: String
    let fileSize: Int64
}

enum MetadataExtractor {
    static func extract(from url: URL, format: BookFormat) -> ExtractedBookMetadata {
        let fallbackTitle = cleanFilename(url)
        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        let hash = computeFastHash(for: url)

        switch format {
        case .pdf:
            return extractPDF(url: url, fallbackTitle: fallbackTitle, hash: hash, fileSize: fileSize)
        case .epub:
            return extractEPUB(url: url, fallbackTitle: fallbackTitle, hash: hash, fileSize: fileSize)
        case .cbz, .cbt, .cbr:
            return extractComic(url: url, format: format, fallbackTitle: fallbackTitle, hash: hash, fileSize: fileSize)
        default:
            return ExtractedBookMetadata(
                title: fallbackTitle,
                author: "",
                coverImageData: nil,
                fileHash: hash,
                fileSize: fileSize
            )
        }
    }

    static func cleanFilename(_ url: URL) -> String {
        var name = url.deletingPathExtension().lastPathComponent
        if name.lowercased().hasSuffix(".fb2") {
            name = String(name.dropLast(4))
        }
        return name
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Computes a fast, deterministic SHA-256 fingerprint using file size + head/tail chunks (handles multi-GB files smoothly)
    static func computeFastHash(for url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return SHA256.hash(data: Data(url.path.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 64 * 1024
        if let head = try? handle.read(upToCount: chunkSize) {
            hasher.update(data: head)
        }
        let fileSize = (try? handle.seekToEnd()) ?? 0
        var sizeLE = fileSize.littleEndian
        withUnsafeBytes(of: &sizeLE) { hasher.update(bufferPointer: $0) }
        if fileSize > UInt64(chunkSize) {
            let tailOffset = fileSize - UInt64(chunkSize)
            try? handle.seek(toOffset: tailOffset)
            if let tail = try? handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func resizeCoverImage(_ image: UIImage, maxWidth: CGFloat = 420) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1.0, maxWidth / size.width)
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return rendered.jpegData(compressionQuality: 0.78)
    }

    private static func extractPDF(url: URL, fallbackTitle: String, hash: String, fileSize: Int64) -> ExtractedBookMetadata {
        guard let doc = PDFDocument(url: url) else {
            return ExtractedBookMetadata(title: fallbackTitle, author: "", coverImageData: nil, fileHash: hash, fileSize: fileSize)
        }
        let attrs = doc.documentAttributes
        let rawTitle = (attrs?[PDFDocumentAttribute.titleAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (rawTitle?.isEmpty == false) ? rawTitle! : fallbackTitle
        let author = (attrs?[PDFDocumentAttribute.authorAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var coverData: Data?
        if let page = doc.page(at: 0) {
            let thumb = page.thumbnail(of: CGSize(width: 420, height: 600), for: .mediaBox)
            coverData = thumb.jpegData(compressionQuality: 0.78)
        }
        return ExtractedBookMetadata(title: title, author: author, coverImageData: coverData, fileHash: hash, fileSize: fileSize)
    }

    private static func extractComic(url: URL, format: BookFormat, fallbackTitle: String, hash: String, fileSize: Int64) -> ExtractedBookMetadata {
        var coverData: Data?
        if let pages = try? ComicArchiveService.listPages(at: url, format: format),
           let first = pages.first,
           let img = ComicArchiveService.loadImage(at: url, format: format, entry: first) {
            coverData = resizeCoverImage(img)
        }
        return ExtractedBookMetadata(title: fallbackTitle, author: "", coverImageData: coverData, fileHash: hash, fileSize: fileSize)
    }

    private static func extractEPUB(url: URL, fallbackTitle: String, hash: String, fileSize: Int64) -> ExtractedBookMetadata {
        guard let archive = try? Archive(url: url, accessMode: .read) else {
            return ExtractedBookMetadata(title: fallbackTitle, author: "", coverImageData: nil, fileHash: hash, fileSize: fileSize)
        }

        func readEntry(_ path: String) -> Data? {
            guard let entry = archive[path] else { return nil }
            var data = Data()
            _ = try? archive.extract(entry) { data.append($0) }
            return data.isEmpty ? nil : data
        }

        // 1. Locate OPF via META-INF/container.xml
        var opfPath: String?
        if let containerData = readEntry("META-INF/container.xml"),
           let xml = String(data: containerData, encoding: .utf8),
           let range = xml.range(of: #"full-path="([^"]+)""#, options: .regularExpression) {
            let match = String(xml[range])
            opfPath = match
                .replacingOccurrences(of: "full-path=\"", with: "")
                .replacingOccurrences(of: "\"", with: "")
        }

        var title = fallbackTitle
        var author = ""
        var coverData: Data?

        if let opfPath, let opfData = readEntry(opfPath), let opf = String(data: opfData, encoding: .utf8) {
            if let extractedTitle = firstXMLTagValue(in: opf, tag: "dc:title"), !extractedTitle.isEmpty {
                title = decodeXMLEntities(extractedTitle)
            }
            if let extractedAuthor = firstXMLTagValue(in: opf, tag: "dc:creator"), !extractedAuthor.isEmpty {
                author = decodeXMLEntities(extractedAuthor)
            }

            let opfDir = (opfPath as NSString).deletingLastPathComponent
            if let coverHref = findEPUBCoverHref(in: opf) {
                let fullCoverPath = opfDir.isEmpty ? coverHref : "\(opfDir)/\(coverHref)"
                if let rawImg = readEntry(fullCoverPath) ?? readEntry(coverHref),
                   let uiImg = UIImage(data: rawImg) {
                    coverData = resizeCoverImage(uiImg)
                }
            }
        }

        // Fallback: pick first cover-like image in archive
        if coverData == nil {
            for entry in archive where entry.type == .file {
                let lower = entry.path.lowercased()
                if lower.contains("cover") && ComicArchiveService.isImagePath(entry.path),
                   let raw = readEntry(entry.path),
                   let img = UIImage(data: raw) {
                    coverData = resizeCoverImage(img)
                    break
                }
            }
        }

        return ExtractedBookMetadata(title: title, author: author, coverImageData: coverData, fileHash: hash, fileSize: fileSize)
    }

    private static func firstXMLTagValue(in xml: String, tag: String) -> String? {
        let pattern = "<\(tag)[^>]*>([\\s\\S]*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return xml[range].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func findEPUBCoverHref(in opf: String) -> String? {
        // EPUB 3: properties="cover-image"
        let epub3Pattern = #"<item[^>]*properties="[^"]*cover-image[^"]*"[^>]*href="([^"]+)"|<item[^>]*href="([^"]+)"[^>]*properties="[^"]*cover-image[^"]*""#
        if let regex = try? NSRegularExpression(pattern: epub3Pattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: opf, range: NSRange(opf.startIndex..., in: opf)) {
            for group in [1, 2] {
                if let range = Range(match.range(at: group), in: opf) {
                    return String(opf[range])
                }
            }
        }
        // EPUB 2: <meta name="cover" content="cover-id"/>
        let metaPattern = #"<meta[^>]*name="cover"[^>]*content="([^"]+)"|<meta[^>]*content="([^"]+)"[^>]*name="cover""#
        if let regex = try? NSRegularExpression(pattern: metaPattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: opf, range: NSRange(opf.startIndex..., in: opf)) {
            var coverId: String?
            for group in [1, 2] {
                if let range = Range(match.range(at: group), in: opf) {
                    coverId = String(opf[range])
                    break
                }
            }
            if let coverId {
                let escapedId = NSRegularExpression.escapedPattern(for: coverId)
                let itemPattern = #"<item[^>]*id=""# + escapedId + #""[^>]*href="([^"]+)"|<item[^>]*href="([^"]+)"[^>]*id=""# + escapedId + #"""#
                if let itemRegex = try? NSRegularExpression(pattern: itemPattern, options: [.caseInsensitive]),
                   let itemMatch = itemRegex.firstMatch(in: opf, range: NSRange(opf.startIndex..., in: opf)) {
                    for group in [1, 2] {
                        if let range = Range(itemMatch.range(at: group), in: opf) {
                            return String(opf[range])
                        }
                    }
                }
            }
        }
        return nil
    }

    private static func decodeXMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
    }
}
