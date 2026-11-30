import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

enum GoogleAuthError: LocalizedError {
    case invalidClientId
    case invalidAuthURL
    case missingAuthCode
    case tokenExchangeFailed(String)
    case missingRefreshToken
    case userCancelled

    var errorDescription: String? {
        switch self {
        case .invalidClientId:
            return "Client ID không hợp lệ. Vui lòng nhập Google OAuth iOS Client ID."
        case .invalidAuthURL:
            return "Không thể tạo URL xác thực Google."
        case .missingAuthCode:
            return "Không nhận được mã xác thực (code) từ Google."
        case .tokenExchangeFailed(let msg):
            return "Lỗi lấy token: \(msg)"
        case .missingRefreshToken:
            return "Tài khoản không có Refresh Token. Vui lòng đăng nhập lại."
        case .userCancelled:
            return "Đã huỷ đăng nhập."
        }
    }
}

struct OAuthTokenResponse: Codable {
    let access_token: String
    let expires_in: Int?
    let refresh_token: String?
    let scope: String?
    let token_type: String?
}

@MainActor
final class GoogleAuthService: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuthService()
    private var activeSession: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes
        let windowScene = scenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
            ?? scenes.first as? UIWindowScene
        return windowScene?.windows.first(where: { $0.isKeyWindow }) ?? ASPresentationAnchor()
    }

    func redirectConfig(for clientId: String) -> (scheme: String, redirectURI: String) {
        let trimmed = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(".apps.googleusercontent.com") {
            let prefix = trimmed.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
            let scheme = "com.googleusercontent.apps.\(prefix)"
            return (scheme, "\(scheme):/oauth2redirect")
        }
        return ("com.olivia.gdrivemanager", "com.olivia.gdrivemanager:/oauth2redirect")
    }

    func signIn(clientId: String) async throws -> OAuthTokenResponse {
        let cleanClientId = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanClientId.isEmpty else { throw GoogleAuthError.invalidClientId }

        let codeVerifier = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)
        let redirect = redirectConfig(for: cleanClientId)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: cleanClientId),
            URLQueryItem(name: "redirect_uri", value: redirect.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/drive https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/userinfo.profile"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent select_account")
        ]

        guard let authURL = components?.url else {
            throw GoogleAuthError.invalidAuthURL
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: redirect.scheme) { url, error in
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: GoogleAuthError.userCancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: GoogleAuthError.missingAuthCode)
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
            self.activeSession = session
            session.start()
        }

        guard let queryItems = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems,
              let code = queryItems.first(where: { $0.name == "code" })?.value else {
            throw GoogleAuthError.missingAuthCode
        }

        return try await exchangeCodeForToken(
            code: code,
            clientId: cleanClientId,
            codeVerifier: codeVerifier,
            redirectURI: redirect.redirectURI
        )
    }

    private func exchangeCodeForToken(
        code: String,
        clientId: String,
        codeVerifier: String,
        redirectURI: String
    ) async throws -> OAuthTokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params: [String: String] = [
            "code": code,
            "client_id": clientId,
            "code_verifier": codeVerifier,
            "redirect_uri": redirectURI,
            "grant_type": "authorization_code"
        ]
        request.httpBody = formEncodedBody(params)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP Error"
            throw GoogleAuthError.tokenExchangeFailed(errText)
        }

        return try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
    }

    func refreshAccessToken(refreshToken: String, clientId: String) async throws -> OAuthTokenResponse {
        let cleanClientId = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanClientId.isEmpty else { throw GoogleAuthError.invalidClientId }
        guard !refreshToken.isEmpty else { throw GoogleAuthError.missingRefreshToken }

        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params: [String: String] = [
            "client_id": cleanClientId,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        request.httpBody = formEncodedBody(params)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP Error"
            throw GoogleAuthError.tokenExchangeFailed(errText)
        }

        return try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
    }

    private func formEncodedBody(_ params: [String: String]) -> Data? {
        var components = URLComponents()
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.percentEncodedQuery?.data(using: .utf8)
    }

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncodedString()
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64URLEncodedString()
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
