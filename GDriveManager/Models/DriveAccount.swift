import Foundation

struct CodableCookie: Codable, Equatable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expiresDate: Date?
    let isSecure: Bool
    let isHTTPOnly: Bool

    init?(httpCookie: HTTPCookie) {
        self.name = httpCookie.name
        self.value = httpCookie.value
        self.domain = httpCookie.domain
        self.path = httpCookie.path
        self.expiresDate = httpCookie.expiresDate
        self.isSecure = httpCookie.isSecure
        self.isHTTPOnly = httpCookie.isHTTPOnly
    }

    func toHTTPCookie() -> HTTPCookie? {
        var props: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path
        ]
        if let expiresDate {
            props[.expires] = expiresDate
        }
        if isSecure {
            props[.secure] = "TRUE"
        }
        return HTTPCookie(properties: props)
    }
}

struct DriveAccount: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var email: String
    var displayName: String
    var label: String
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date?
    var clientId: String?
    var storageUsed: Int64?
    var storageLimit: Int64?
    var notes: String
    var colorHex: String
    var webCookies: [CodableCookie]?
    var createdAt: Date = Date()
    var lastSyncedAt: Date?

    var isTokenExpired: Bool {
        guard let expiresAt else { return false }
        return Date() >= expiresAt.addingTimeInterval(-60)
    }

    var hasOAuthToken: Bool {
        !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasWebSession: Bool {
        !(webCookies?.isEmpty ?? true)
    }

    var storageSummary: String {
        guard let used = storageUsed else { return "Chưa đồng bộ dung lượng" }
        let usedStr = ByteCountFormatter.string(fromByteCount: used, countStyle: .file)
        if let limit = storageLimit, limit > 0 {
            let limitStr = ByteCountFormatter.string(fromByteCount: limit, countStyle: .file)
            return "\(usedStr) / \(limitStr)"
        }
        return "\(usedStr) đã dùng"
    }

    var storageProgress: Double {
        guard let used = storageUsed, let limit = storageLimit, limit > 0 else { return 0 }
        return min(max(Double(used) / Double(limit), 0), 1)
    }
}

struct DriveFile: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let mimeType: String
    let size: String?
    let modifiedTime: String?
    let webViewLink: String?
    let parents: [String]?

    var isFolder: Bool {
        mimeType == "application/vnd.google-apps.folder"
    }

    var formattedSize: String {
        if isFolder { return "Thư mục" }
        guard let sizeStr = size, let bytes = Int64(sizeStr) else { return "—" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var systemImageName: String {
        if isFolder { return "folder.fill" }
        if mimeType.contains("image") { return "photo.fill" }
        if mimeType.contains("video") { return "film.fill" }
        if mimeType.contains("audio") { return "music.note" }
        if mimeType.contains("pdf") { return "doc.richtext.fill" }
        if mimeType.contains("spreadsheet") || mimeType.contains("excel") { return "tablecells.fill" }
        if mimeType.contains("presentation") { return "play.rectangle.fill" }
        if mimeType.contains("zip") || mimeType.contains("archive") || mimeType.contains("compressed") { return "archivebox.fill" }
        return "doc.fill"
    }
}

struct DriveFileListResponse: Codable {
    let files: [DriveFile]
    let nextPageToken: String?
}

struct DriveAboutResponse: Codable {
    struct UserInfo: Codable {
        let displayName: String?
        let emailAddress: String?
    }
    struct StorageQuota: Codable {
        let limit: String?
        let usage: String?
        let usageInDrive: String?
    }
    let user: UserInfo?
    let storageQuota: StorageQuota?
}
