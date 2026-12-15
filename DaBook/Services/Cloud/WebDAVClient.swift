import Foundation

enum WebDAVError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Địa chỉ máy chủ WebDAV không hợp lệ."
        case .httpError(let code): return "Máy chủ WebDAV trả về lỗi HTTP \(code)."
        case .emptyResponse: return "Không nhận được dữ liệu từ máy chủ WebDAV."
        }
    }
}

final class WebDAVClient: CloudProvider {
    let baseURL: URL
    let username: String
    let password: String

    init(baseURL: URL, username: String, password: String) {
        self.baseURL = baseURL
        self.username = username
        self.password = password
    }

    func listItems(at path: String = "") async throws -> [CloudFileItem] {
        let targetURL = buildURL(for: path)
        var request = URLRequest(url: targetURL)
        request.httpMethod = "PROPFIND"
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        applyAuth(to: &request)

        let body = """
        <?xml version="1.0" encoding="utf-8" ?>
        <D:propfind xmlns:D="DAV:">
          <D:prop>
            <D:displayname/>
            <D:resourcetype/>
            <D:getcontentlength/>
            <D:getlastmodified/>
          </D:prop>
        </D:propfind>
        """
        request.httpBody = body.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WebDAVError.httpError(http.statusCode)
        }
        return WebDAVXMLParser.parse(data: data, requestedPath: targetURL.path)
    }

    func downloadFile(_ item: CloudFileItem, to destinationURL: URL) async throws -> URL {
        let fileURL = buildURL(for: item.path)
        var request = URLRequest(url: fileURL)
        request.httpMethod = "GET"
        applyAuth(to: &request)

        let (tempURL, response) = try await URLSession.shared.download(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WebDAVError.httpError(http.statusCode)
        }
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try? FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: destinationURL)
        return destinationURL
    }

    private func buildURL(for path: String) -> URL {
        if path.isEmpty || path == "/" {
            return baseURL
        }
        if path.hasPrefix("http://") || path.hasPrefix("https://"), let full = URL(string: path) {
            return full
        }
        if path.hasPrefix("/") {
            var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
            comps?.path = path
            return comps?.url ?? baseURL
        }
        return baseURL.appendingPathComponent(path)
    }

    private func applyAuth(to request: inout URLRequest) {
        guard !username.isEmpty else { return }
        let raw = "\(username):\(password)"
        if let encoded = raw.data(using: .utf8)?.base64EncodedString() {
            request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        }
    }
}

final class WebDAVXMLParser: NSObject, XMLParserDelegate {
    private var items: [CloudFileItem] = []
    private var requestedPath: String = ""

    private var insideResponse = false
    private var currentElement = ""
    private var currentHref = ""
    private var currentDisplayName = ""
    private var currentSize: Int64 = 0
    private var currentIsCollection = false

    static func parse(data: Data, requestedPath: String) -> [CloudFileItem] {
        let parserObj = WebDAVXMLParser()
        parserObj.requestedPath = normalizePath(requestedPath)
        let xml = XMLParser(data: data)
        xml.delegate = parserObj
        xml.parse()
        return parserObj.items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func normalizePath(_ p: String) -> String {
        let decoded = p.removingPercentEncoding ?? p
        return decoded.hasSuffix("/") && decoded.count > 1 ? String(decoded.dropLast()) : decoded
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let local = localName(elementName)
        currentElement = local
        if local == "response" {
            insideResponse = true
            currentHref = ""
            currentDisplayName = ""
            currentSize = 0
            currentIsCollection = false
        } else if local == "collection" && insideResponse {
            currentIsCollection = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideResponse else { return }
        switch currentElement {
        case "href":
            currentHref += string
        case "displayname":
            currentDisplayName += string
        case "getcontentlength":
            if let val = Int64(string.trimmingCharacters(in: .whitespacesAndNewlines)) {
                currentSize = val
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let local = localName(elementName)
        if local == "response" && insideResponse {
            insideResponse = false
            let trimmedHref = currentHref.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedHref = Self.normalizePath(URL(string: trimmedHref)?.path ?? trimmedHref)

            // Skip self directory entry
            if normalizedHref == requestedPath { return }

            let fallbackName = (normalizedHref as NSString).lastPathComponent
            let cleanName = currentDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = cleanName.isEmpty ? fallbackName : cleanName
            guard !name.isEmpty else { return }

            items.append(CloudFileItem(
                id: normalizedHref,
                name: name,
                path: normalizedHref,
                isDirectory: currentIsCollection,
                size: currentSize,
                modifiedAt: nil
            ))
        }
        currentElement = ""
    }

    private func localName(_ name: String) -> String {
        if let idx = name.firstIndex(of: ":") {
            return String(name[name.index(after: idx)...]).lowercased()
        }
        return name.lowercased()
    }
}
