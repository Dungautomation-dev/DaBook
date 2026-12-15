import Foundation

struct CloudFileItem: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let isDirectory: Bool
    let size: Int64
    let modifiedAt: Date?

    var bookFormat: BookFormat? {
        guard !isDirectory else { return nil }
        return BookFormat.from(url: URL(fileURLWithPath: name))
    }
}

protocol CloudProvider {
    func listItems(at path: String) async throws -> [CloudFileItem]
    func downloadFile(_ item: CloudFileItem, to destinationURL: URL) async throws -> URL
}
