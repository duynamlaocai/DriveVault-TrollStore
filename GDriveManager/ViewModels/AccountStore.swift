import Foundation
import SwiftUI
import LocalAuthentication

@MainActor
final class AccountStore: ObservableObject {
    @Published var accounts: [DriveAccount] = []
    @Published var activeAccountId: UUID?
    @Published var defaultClientId: String = ""
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var isLocked: Bool = false

    @AppStorage("faceIDLockEnabled") var faceIDLockEnabled: Bool = false
    @AppStorage("lastActiveAccountId") private var storedActiveId: String = ""

    init() {
        accounts = KeychainService.shared.loadAccounts()
        defaultClientId = KeychainService.shared.loadDefaultClientId()
        if let uuid = UUID(uuidString: storedActiveId), accounts.contains(where: { $0.id == uuid }) {
            activeAccountId = uuid
        } else {
            activeAccountId = accounts.first?.id
        }
        if faceIDLockEnabled {
            isLocked = true
        }
    }

    var activeAccount: DriveAccount? {
        accounts.first(where: { $0.id == activeAccountId })
    }

    func selectAccount(_ account: DriveAccount) {
        activeAccountId = account.id
        storedActiveId = account.id.uuidString
    }

    func saveClientId(_ clientId: String) {
        let trimmed = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        defaultClientId = trimmed
        KeychainService.shared.saveDefaultClientId(trimmed)
    }

    func authenticateWithBiometrics() {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Mở khoá DriveVault") { success, _ in
                Task { @MainActor in
                    if success {
                        self.isLocked = false
                    }
                }
            }
        } else {
            isLocked = false
        }
    }

    func signInWithGoogle(clientId: String, label: String, colorHex: String) async {
        isLoading = true
        defer { isLoading = false }

        do {
            let cleanId = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanId.isEmpty {
                saveClientId(cleanId)
            }
            let tokenRes = try await GoogleAuthService.shared.signIn(clientId: cleanId)
            let about = try await GoogleDriveService.shared.fetchAbout(accessToken: tokenRes.access_token)

            let email = about.user?.emailAddress ?? "google-user@gmail.com"
            let name = about.user?.displayName ?? email
            let used = Int64(about.storageQuota?.usage ?? "")
            let limit = Int64(about.storageQuota?.limit ?? "")
            let expiresAt = tokenRes.expires_in.map { Date().addingTimeInterval(TimeInterval($0)) }

            if let idx = accounts.firstIndex(where: { $0.email.lowercased() == email.lowercased() }) {
                accounts[idx].displayName = name
                accounts[idx].accessToken = tokenRes.access_token
                if let rt = tokenRes.refresh_token { accounts[idx].refreshToken = rt }
                accounts[idx].expiresAt = expiresAt
                accounts[idx].clientId = cleanId
                accounts[idx].storageUsed = used
                accounts[idx].storageLimit = limit
                accounts[idx].lastSyncedAt = Date()
                if !label.isEmpty { accounts[idx].label = label }
                selectAccount(accounts[idx])
            } else {
                let newAccount = DriveAccount(
                    email: email,
                    displayName: name,
                    label: label.isEmpty ? "Tài khoản" : label,
                    accessToken: tokenRes.access_token,
                    refreshToken: tokenRes.refresh_token,
                    expiresAt: expiresAt,
                    clientId: cleanId,
                    storageUsed: used,
                    storageLimit: limit,
                    notes: "",
                    colorHex: colorHex,
                    lastSyncedAt: Date()
                )
                accounts.append(newAccount)
                selectAccount(newAccount)
            }
            persist()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addManualAccount(
        email: String,
        displayName: String,
        label: String,
        accessToken: String,
        refreshToken: String,
        clientId: String,
        notes: String,
        colorHex: String
    ) async {
        isLoading = true
        defer { isLoading = false }

        var newAccount = DriveAccount(
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            displayName: displayName.isEmpty ? email : displayName,
            label: label.isEmpty ? "Thủ công" : label,
            accessToken: accessToken.trimmingCharacters(in: .whitespacesAndNewlines),
            refreshToken: refreshToken.isEmpty ? nil : refreshToken.trimmingCharacters(in: .whitespacesAndNewlines),
            expiresAt: nil,
            clientId: clientId.isEmpty ? defaultClientId : clientId,
            storageUsed: nil,
            storageLimit: nil,
            notes: notes,
            colorHex: colorHex
        )

        if newAccount.hasOAuthToken {
            if let about = try? await GoogleDriveService.shared.fetchAbout(accessToken: newAccount.accessToken) {
                if let e = about.user?.emailAddress, newAccount.email.isEmpty { newAccount.email = e }
                if let d = about.user?.displayName { newAccount.displayName = d }
                newAccount.storageUsed = Int64(about.storageQuota?.usage ?? "")
                newAccount.storageLimit = Int64(about.storageQuota?.limit ?? "")
                newAccount.lastSyncedAt = Date()
            }
        }

        accounts.append(newAccount)
        selectAccount(newAccount)
        persist()
    }

    func addWebSessionAccount(
        email: String,
        displayName: String,
        label: String,
        colorHex: String,
        cookies: [CodableCookie]
    ) {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = displayName.isEmpty ? (cleanEmail.isEmpty ? "Google Account" : cleanEmail) : displayName

        if !cleanEmail.isEmpty,
           let idx = accounts.firstIndex(where: { $0.email.lowercased() == cleanEmail.lowercased() }) {
            accounts[idx].webCookies = cookies
            accounts[idx].lastSyncedAt = Date()
            if !label.isEmpty { accounts[idx].label = label }
            selectAccount(accounts[idx])
        } else {
            let newAccount = DriveAccount(
                email: cleanEmail.isEmpty ? "google-web-\(accounts.count + 1)@gmail.com" : cleanEmail,
                displayName: name,
                label: label.isEmpty ? "Web Login" : label,
                accessToken: "",
                refreshToken: nil,
                expiresAt: nil,
                clientId: nil,
                storageUsed: nil,
                storageLimit: nil,
                notes: "Đăng nhập trực tiếp qua Google Web",
                colorHex: colorHex,
                webCookies: cookies,
                lastSyncedAt: Date()
            )
            accounts.append(newAccount)
            selectAccount(newAccount)
        }
        persist()
    }

    func updateAccount(_ updated: DriveAccount) {
        guard let idx = accounts.firstIndex(where: { $0.id == updated.id }) else { return }
        accounts[idx] = updated
        persist()
    }

    func deleteAccount(at offsets: IndexSet) {
        accounts.remove(atOffsets: offsets)
        if activeAccountId == nil || !accounts.contains(where: { $0.id == activeAccountId }) {
            activeAccountId = accounts.first?.id
            storedActiveId = activeAccountId?.uuidString ?? ""
        }
        persist()
    }

    func deleteAccount(_ account: DriveAccount) {
        accounts.removeAll(where: { $0.id == account.id })
        if activeAccountId == account.id {
            activeAccountId = accounts.first?.id
            storedActiveId = activeAccountId?.uuidString ?? ""
        }
        persist()
    }

    func validAccessToken(for accountId: UUID) async throws -> String {
        guard let idx = accounts.firstIndex(where: { $0.id == accountId }) else {
            throw DriveAPIError.unauthorized
        }
        let account = accounts[idx]
        if !account.isTokenExpired && account.hasOAuthToken {
            return account.accessToken
        }
        guard let rt = account.refreshToken, !rt.isEmpty else {
            if account.hasOAuthToken { return account.accessToken }
            throw GoogleAuthError.missingRefreshToken
        }
        let cid = (account.clientId?.isEmpty == false ? account.clientId! : defaultClientId)
        let refreshed = try await GoogleAuthService.shared.refreshAccessToken(refreshToken: rt, clientId: cid)
        accounts[idx].accessToken = refreshed.access_token
        accounts[idx].expiresAt = refreshed.expires_in.map { Date().addingTimeInterval(TimeInterval($0)) }
        persist()
        return refreshed.access_token
    }

    func syncQuota(for account: DriveAccount) async {
        do {
            let token = try await validAccessToken(for: account.id)
            let about = try await GoogleDriveService.shared.fetchAbout(accessToken: token)
            guard let idx = accounts.firstIndex(where: { $0.id == account.id }) else { return }
            accounts[idx].displayName = about.user?.displayName ?? accounts[idx].displayName
            accounts[idx].storageUsed = Int64(about.storageQuota?.usage ?? "")
            accounts[idx].storageLimit = Int64(about.storageQuota?.limit ?? "")
            accounts[idx].lastSyncedAt = Date()
            persist()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func exportAccountsJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(accounts),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    func importAccountsJSON(_ json: String) throws {
        guard let data = json.data(using: .utf8) else { return }
        let imported = try JSONDecoder().decode([DriveAccount].self, from: data)
        for acc in imported {
            if !accounts.contains(where: { $0.email.lowercased() == acc.email.lowercased() }) {
                accounts.append(acc)
            }
        }
        if activeAccountId == nil {
            activeAccountId = accounts.first?.id
        }
        persist()
    }

    private func persist() {
        KeychainService.shared.saveAccounts(accounts)
    }
}
