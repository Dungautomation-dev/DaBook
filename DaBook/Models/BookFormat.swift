import Foundation
import UniformTypeIdentifiers

enum BookFormat: String, Codable, CaseIterable, Identifiable {
    case pdf
    case epub
    case mobi
    case prc
    case azw
    case azw3
    case kf8
    case fb2
    case cbz
    case cbr
    case cbt
    case djvu
    case txt
    case md
    case rtf
    case html
    case docx

    var id: String { rawValue }

    var displayName: String {
        rawValue.uppercased()
    }

    var engineKind: ReaderEngineKind {
        switch self {
        case .pdf:
            return .pdf
        case .cbz, .cbr, .cbt:
            return .comic
        case .epub, .mobi, .prc, .azw, .azw3, .kf8, .fb2:
            return .foliate
        case .djvu:
            return .djvu
        case .txt, .md, .rtf, .html, .docx:
            return .reflowableDocument
        }
    }

    static func from(url: URL) -> BookFormat? {
        let lowerName = url.lastPathComponent.lowercased()
        if lowerName.hasSuffix(".fb2.zip") {
            return .fb2
        }
        return from(extension: url.pathExtension)
    }

    static func from(extension ext: String) -> BookFormat? {
        switch ext.lowercased() {
        case "pdf": return .pdf
        case "epub": return .epub
        case "mobi": return .mobi
        case "prc": return .prc
        case "azw": return .azw
        case "azw3": return .azw3
        case "kf8": return .kf8
        case "fb2": return .fb2
        case "cbz": return .cbz
        case "cbr": return .cbr
        case "cbt": return .cbt
        case "djvu", "djv": return .djvu
        case "txt": return .txt
        case "md", "markdown": return .md
        case "rtf": return .rtf
        case "html", "htm": return .html
        case "docx": return .docx
        default: return nil
        }
    }

    static var supportedExtensions: Set<String> {
        ["pdf", "epub", "mobi", "prc", "azw", "azw3", "kf8", "fb2", "cbz", "cbr", "cbt", "djvu", "djv", "txt", "md", "markdown", "rtf", "html", "htm", "docx"]
    }

    static var allowedContentTypes: [UTType] {
        var types: [UTType] = [
            .pdf,
            .plainText,
            .rtf,
            .html,
            .data,
            .item
        ]
        let extraIds = [
            "org.idpf.epub-container",
            "net.daringfireball.markdown",
            "org.openxmlformats.wordprocessingml.document",
            "com.dabook.mobi",
            "com.dabook.azw",
            "com.dabook.azw3",
            "com.dabook.fb2",
            "com.dabook.cbz",
            "com.dabook.cbr",
            "com.dabook.cbt",
            "com.dabook.djvu"
        ]
        for id in extraIds {
            if let ut = UTType(id) {
                types.append(ut)
            }
        }
        return types
    }
}

enum ReaderEngineKind {
    case pdf
    case comic
    case foliate
    case djvu
    case reflowableDocument
}
