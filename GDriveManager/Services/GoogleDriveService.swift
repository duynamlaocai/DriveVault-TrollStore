import Foundation

enum DriveAPIError: LocalizedError {
    case invalidURL
    case unauthorized
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL API không hợp lệ."
        case .unauthorized:
            return "Token hết hạn hoặc không hợp lệ (401)."
        case .apiError(let msg):
            return msg
        }
    }
}

final class GoogleDriveService {
    static let shared = GoogleDriveService()
    private init() {}

    func fetchAbout(accessToken: String) async throws -> DriveAboutResponse {
        let urlString = "https://www.googleapis.com/drive/v3/about?fields=user(displayName,emailAddress),storageQuota(limit,usage,usageInDrive)"
        guard let url = URL(string: urlString) else { throw DriveAPIError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)
        return try JSONDecoder().decode(DriveAboutResponse.self, from: data)
    }

    func listFiles(accessToken: String, folderId: String = "root", query: String = "") async throws -> [DriveFile] {
        var qParts = ["trashed = false"]
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedQuery.isEmpty {
            qParts.append("'\(folderId)' in parents")
        } else {
            let escaped = trimmedQuery.replacingOccurrences(of: "'", with: "\\'")
            qParts.append("name contains '\(escaped)'")
        }

        var components = URLComponents(string: "https://www.googleapis.com/drive/v3/files")
        components?.queryItems = [
            URLQueryItem(name: "q", value: qParts.joined(separator: " and ")),
            URLQueryItem(name: "fields", value: "files(id,name,mimeType,size,modifiedTime,webViewLink,parents),nextPageToken"),
            URLQueryItem(name: "orderBy", value: "folder,modifiedTime desc"),
            URLQueryItem(name: "pageSize", value: "100")
        ]

        guard let url = components?.url else { throw DriveAPIError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)
        let decoded = try JSONDecoder().decode(DriveFileListResponse.self, from: data)
        return decoded.files
    }

    func createFolder(accessToken: String, name: String, parentId: String = "root") async throws -> DriveFile {
        guard let url = URL(string: "https://www.googleapis.com/drive/v3/files") else {
            throw DriveAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "name": name,
            "mimeType": "application/vnd.google-apps.folder",
            "parents": [parentId]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)
        return try JSONDecoder().decode(DriveFile.self, from: data)
    }

    func uploadFile(accessToken: String, fileURL: URL, parentId: String = "root") async throws -> DriveFile {
        guard let url = URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart") else {
            throw DriveAPIError.invalidURL
        }
        let fileData = try Data(contentsOf: fileURL)
        let boundary = "Boundary-\(UUID().uuidString)"
        let metadata: [String: Any] = [
            "name": fileURL.lastPathComponent,
            "parents": [parentId]
        ]
        let metadataData = try JSONSerialization.data(withJSONObject: metadata)

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json; charset=UTF-8\r\n\r\n".data(using: .utf8)!)
        body.append(metadataData)
        body.append("\r\n--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)
        return try JSONDecoder().decode(DriveFile.self, from: data)
    }

    func downloadFile(accessToken: String, file: DriveFile) async throws -> URL {
        guard let url = URL(string: "https://www.googleapis.com/drive/v3/files/\(file.id)?alt=media") else {
            throw DriveAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(file.name)
        try data.write(to: tempURL, options: .atomic)
        return tempURL
    }

    func trashFile(accessToken: String, fileId: String) async throws {
        guard let url = URL(string: "https://www.googleapis.com/drive/v3/files/\(fileId)") else {
            throw DriveAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["trashed": true])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response: response, data: data)
    }

    private func validateHTTP(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 401 {
            throw DriveAPIError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw DriveAPIError.apiError(msg)
        }
    }
}
