import Foundation
import UIKit
import ZIPFoundation

enum ReflowableConverter {
    static func toHTML(from url: URL, format: BookFormat) throws -> String {
        switch format {
        case .html:
            return decodeText(from: url)
        case .txt:
            return plainTextToHTML(decodeText(from: url))
        case .md:
            return markdownToHTML(decodeText(from: url))
        case .rtf:
            return rtfToHTML(from: url)
        case .docx:
            return try docxToHTML(from: url)
        default:
            return plainTextToHTML(decodeText(from: url))
        }
    }

    static func decodeText(from url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "" }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        if let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        let win1258 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsVietnamese.rawValue)
            )
        )
        if let win = String(data: data, encoding: win1258) { return win }
        if let latin = String(data: data, encoding: .isoLatin1) { return latin }
        return String(decoding: data, as: UTF8.self)
    }

    static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func plainTextToHTML(_ text: String) -> String {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let paragraphs = normalized.components(separatedBy: "\n\n")
        return paragraphs.map { para in
            let trimmed = para.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return "" }
            // Detect chapter-like lines for automatic TOC
            let lower = trimmed.lowercased()
            if trimmed.count < 90 && !trimmed.contains("\n") &&
                (lower.hasPrefix("chương ") || lower.hasPrefix("chapter ") || lower.hasPrefix("phần ")) {
                return "<h2>\(escapeHTML(trimmed))</h2>"
            }
            let body = escapeHTML(trimmed).replacingOccurrences(of: "\n", with: "<br/>")
            return "<p>\(body)</p>"
        }.joined(separator: "\n")
    }

    static func markdownToHTML(_ md: String) -> String {
        let lines = md.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var out: [String] = []
        var inCode = false
        var codeBuffer: [String] = []

        for line in lines {
            if line.hasPrefix("```") {
                if inCode {
                    out.append("<pre><code>\(escapeHTML(codeBuffer.joined(separator: "\n")))</code></pre>")
                    codeBuffer.removeAll()
                    inCode = false
                } else {
                    inCode = true
                }
                continue
            }
            if inCode {
                codeBuffer.append(line)
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("### ") {
                out.append("<h3>\(inlineMarkdown(String(trimmed.dropFirst(4))))</h3>")
            } else if trimmed.hasPrefix("## ") {
                out.append("<h2>\(inlineMarkdown(String(trimmed.dropFirst(3))))</h2>")
            } else if trimmed.hasPrefix("# ") {
                out.append("<h1>\(inlineMarkdown(String(trimmed.dropFirst(2))))</h1>")
            } else if trimmed.hasPrefix("> ") {
                out.append("<blockquote>\(inlineMarkdown(String(trimmed.dropFirst(2))))</blockquote>")
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                out.append("<p>• \(inlineMarkdown(String(trimmed.dropFirst(2))))</p>")
            } else {
                out.append("<p>\(inlineMarkdown(trimmed))</p>")
            }
        }
        return out.joined(separator: "\n")
    }

    private static func inlineMarkdown(_ text: String) -> String {
        var s = escapeHTML(text)
        s = s.replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "<strong>$1</strong>", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\*(.+?)\*"#, with: "<em>$1</em>", options: .regularExpression)
        s = s.replacingOccurrences(of: #"`(.+?)`"#, with: "<code>$1</code>", options: .regularExpression)
        return s
    }

    private static func rtfToHTML(from url: URL) -> String {
        guard let data = try? Data(contentsOf: url),
              let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
              ) else {
            return plainTextToHTML(decodeText(from: url))
        }
        if let htmlData = try? attr.data(
            from: NSRange(location: 0, length: attr.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.html]
        ), let html = String(data: htmlData, encoding: .utf8) {
            return html
        }
        return plainTextToHTML(attr.string)
    }

    private static func docxToHTML(from url: URL) throws -> String {
        guard let archive = try? Archive(url: url, accessMode: .read),
              let docEntry = archive["word/document.xml"] else {
            return "<p>Không thể giải mã nội dung DOCX.</p>"
        }
        var xmlData = Data()
        _ = try archive.extract(docEntry) { xmlData.append($0) }
        let parser = DOCXHTMLParser()
        return parser.parse(data: xmlData)
    }
}

private final class DOCXHTMLParser: NSObject, XMLParserDelegate {
    private var htmlBlocks: [String] = []
    private var currentParagraphText = ""
    private var currentStyle = ""
    private var insideText = false

    func parse(data: Data) -> String {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return htmlBlocks.joined(separator: "\n")
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "w:p" || elementName.hasSuffix(":p") {
            currentParagraphText = ""
            currentStyle = ""
        } else if elementName == "w:pStyle" || elementName.hasSuffix(":pStyle") {
            currentStyle = attributeDict["w:val"] ?? attributeDict["val"] ?? ""
        } else if elementName == "w:t" || elementName.hasSuffix(":t") {
            insideText = true
        } else if elementName == "w:br" || elementName.hasSuffix(":br") {
            currentParagraphText += "\n"
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideText {
            currentParagraphText += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "w:t" || elementName.hasSuffix(":t") {
            insideText = false
        } else if elementName == "w:p" || elementName.hasSuffix(":p") {
            let trimmed = currentParagraphText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let escaped = ReflowableConverter.escapeHTML(trimmed).replacingOccurrences(of: "\n", with: "<br/>")
                let lowerStyle = currentStyle.lowercased()
                if lowerStyle.contains("heading1") || lowerStyle == "title" {
                    htmlBlocks.append("<h1>\(escaped)</h1>")
                } else if lowerStyle.contains("heading2") {
                    htmlBlocks.append("<h2>\(escaped)</h2>")
                } else if lowerStyle.contains("heading3") {
                    htmlBlocks.append("<h3>\(escaped)</h3>")
                } else {
                    htmlBlocks.append("<p>\(escaped)</p>")
                }
            }
        }
    }
}
