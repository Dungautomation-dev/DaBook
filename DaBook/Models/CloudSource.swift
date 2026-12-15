import Foundation
import SwiftData

enum CloudSourceType: String, Codable, CaseIterable, Identifiable {
    case webdav
    case googleDrive
    case oneDrive

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .webdav: return "WebDAV"
        case .googleDrive: return "Google Drive"
        case .oneDrive: return "OneDrive"
        }
    }

    var systemImage: String {
        switch self {
        case .webdav: return "server.rack"
        case .googleDrive: return "externaldrive.badge.icloud"
        case .oneDrive: return "cloud"
        }
    }
}

@Model
final class CloudSource {
    @Attribute(.unique) var id: UUID
    var name: String
    var typeRaw: String
    var baseURL: String
    var username: String
    var createdAt: Date

    var type: CloudSourceType {
        get { CloudSourceType(rawValue: typeRaw) ?? .webdav }
        set { typeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        type: CloudSourceType = .webdav,
        baseURL: String,
        username: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.typeRaw = type.rawValue
        self.baseURL = baseURL
        self.username = username
        self.createdAt = createdAt
    }
}
