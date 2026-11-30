import SwiftUI

struct AccountsView: View {
    @EnvironmentObject var store: AccountStore
    @State private var showAddSheet = false
    @State private var showGoogleWebLogin = false
    @State private var editingAccount: DriveAccount?

    var body: some View {
        NavigationStack {
            List {
                if store.accounts.isEmpty {
                    Section {
                        VStack(spacing: 14) {
                            DriveVaultLogoView(size: 72)
                            Text("DriveVault — Quản lý Google Drive")
                                .font(.headline)
                            Text("Đăng nhập nhiều tài khoản Google Drive tách biệt, an toàn trong Keychain.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)

                            Button {
                                showGoogleWebLogin = true
                            } label: {
                                Label("Đăng nhập bằng Google", systemImage: "g.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 4)

                            Button("Thêm bằng OAuth / Token thủ công") {
                                showAddSheet = true
                            }
                            .font(.footnote)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                } else {
                    Section {
                        Button {
                            showGoogleWebLogin = true
                        } label: {
                            Label("Đăng nhập thêm tài khoản Google", systemImage: "g.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }

                    Section("Danh sách tài khoản (\(store.accounts.count))") {
                        ForEach(store.accounts) { account in
                            AccountRowView(
                                account: account,
                                isActive: account.id == store.activeAccountId
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.selectAccount(account)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    store.deleteAccount(account)
                                } label: {
                                    Label("Xoá", systemImage: "trash")
                                }
                                Button {
                                    editingAccount = account
                                } label: {
                                    Label("Sửa", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    Task { await store.syncQuota(for: account) }
                                } label: {
                                    Label("Đồng bộ", systemImage: "arrow.clockwise")
                                }
                                .tint(.blue)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tài khoản Drive")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddAccountView()
            }
            .sheet(isPresented: $showGoogleWebLogin) {
                GoogleWebLoginView(label: "Google", colorHex: "3B82F6")
            }
            .sheet(item: $editingAccount) { acc in
                EditAccountView(account: acc)
            }
            .overlay {
                if store.isLoading {
                    ProgressView("Đang xử lý...")
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}

struct AccountRowView: View {
    let account: DriveAccount
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color(hex: account.colorHex))
                    .frame(width: 40, height: 40)
                    .overlay {
                        Text(String(account.displayName.prefix(1)).uppercased())
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(account.displayName)
                            .font(.headline)
                            .lineLimit(1)
                        if isActive {
                            Text("ĐANG CHỌN")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.18))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                    }
                    Text(account.email.isEmpty ? "Chưa có email" : account.email)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(account.label)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(hex: account.colorHex).opacity(0.15))
                    .foregroundStyle(Color(hex: account.colorHex))
                    .clipShape(Capsule())
            }

            if account.storageLimit != nil || account.storageUsed != nil {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: account.storageProgress)
                        .tint(account.storageProgress > 0.85 ? .red : Color(hex: account.colorHex))
                    HStack {
                        Text(account.storageSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        tokenBadge
                    }
                }
            } else {
                HStack {
                    Text(account.notes.isEmpty ? "Vuốt phải để đồng bộ dung lượng" : account.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    tokenBadge
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var tokenBadge: some View {
        if !account.hasOAuthToken && account.hasWebSession {
            Label("Web Session", systemImage: "globe.badge.chevron.backward")
                .font(.caption2)
                .foregroundStyle(.blue)
        } else if !account.hasOAuthToken {
            Label("Chưa có Token", systemImage: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundStyle(.orange)
        } else if account.isTokenExpired && (account.refreshToken == nil || account.refreshToken?.isEmpty == true) {
            Label("Hết hạn", systemImage: "clock.badge.exclamationmark")
                .font(.caption2)
                .foregroundStyle(.red)
        } else {
            Label("Sẵn sàng", systemImage: "checkmark.seal.fill")
                .font(.caption2)
                .foregroundStyle(.green)
        }
    }
}

struct AddAccountView: View {
    @EnvironmentObject var store: AccountStore
    @Environment(\.dismiss) var dismiss

    @State private var mode = 0
    @State private var showWebLogin = false
    @State private var clientId = ""
    @State private var label = "Cá nhân"
    @State private var colorHex = "3B82F6"

    @State private var email = ""
    @State private var displayName = ""
    @State private var accessToken = ""
    @State private var refreshToken = ""
    @State private var notes = ""

    private let palette = ["3B82F6", "10B981", "F59E0B", "EF4444", "8B5CF6", "EC4899"]

    var body: some View {
        NavigationStack {
            Form {
                Picker("Phương thức", selection: $mode) {
                    Text("Google Login").tag(0)
                    Text("OAuth API").tag(1)
                    Text("Token").tag(2)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                Section("Phân loại") {
                    TextField("Nhãn (VD: Công việc, Backup...)", text: $label)
                    HStack {
                        Text("Màu thẻ")
                        Spacer()
                        ForEach(palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 24, height: 24)
                                .overlay {
                                    if colorHex == hex {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                                .onTapGesture { colorHex = hex }
                        }
                    }
                }

                if mode == 0 {
                    Section("Đăng nhập trực tiếp bằng Google") {
                        Text("Không cần cấu hình Client ID. Phiên đăng nhập tách biệt hoàn toàn và tự động lưu cookie vào Keychain để chuyển nhanh trên tab Web Drive.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button {
                            showWebLogin = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("Đăng nhập bằng Google", systemImage: "g.circle.fill")
                                    .font(.headline)
                                Spacer()
                            }
                        }
                    }
                } else if mode == 1 {
                    Section("Google OAuth 2.0 (PKCE)") {
                        TextField("iOS OAuth Client ID", text: $clientId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Text("Dùng OAuth Client ID loại iOS từ Google Cloud Console. Phiên đăng nhập tách biệt hoàn toàn (Ephemeral), cho phép thêm nhiều tài khoản không bị ghi đè.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Section {
                        Button {
                            Task {
                                let cid = clientId.isEmpty ? store.defaultClientId : clientId
                                await store.signInWithGoogle(clientId: cid, label: label, colorHex: colorHex)
                                if store.errorMessage == nil {
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Label("Đăng nhập với Google", systemImage: "person.badge.key.fill")
                                    .font(.headline)
                                Spacer()
                            }
                        }
                        .disabled(clientId.isEmpty && store.defaultClientId.isEmpty)
                    }
                } else {
                    Section("Thông tin tài khoản") {
                        TextField("Email Google", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Tên hiển thị", text: $displayName)
                        TextField("Ghi chú", text: $notes)
                    }

                    Section("OAuth Token (tuỳ chọn)") {
                        TextField("Access Token (ya29...)", text: $accessToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Refresh Token (1//...)", text: $refreshToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Section {
                        Button("Lưu tài khoản") {
                            Task {
                                await store.addManualAccount(
                                    email: email,
                                    displayName: displayName,
                                    label: label,
                                    accessToken: accessToken,
                                    refreshToken: refreshToken,
                                    clientId: clientId,
                                    notes: notes,
                                    colorHex: colorHex
                                )
                                dismiss()
                            }
                        }
                        .disabled(email.trimmingCharacters(in: .whitespaces).isEmpty && accessToken.isEmpty)
                    }
                }
            }
            .navigationTitle("Thêm tài khoản")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Huỷ") { dismiss() }
                }
            }
            .onAppear {
                clientId = store.defaultClientId
            }
            .sheet(isPresented: $showWebLogin) {
                GoogleWebLoginView(label: label, colorHex: colorHex)
            }
            .onChange(of: store.accounts.count) { _ in
                if showWebLogin {
                    dismiss()
                }
            }
        }
    }
}

struct EditAccountView: View {
    @EnvironmentObject var store: AccountStore
    @Environment(\.dismiss) var dismiss
    @State var account: DriveAccount

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin") {
                    TextField("Tên hiển thị", text: $account.displayName)
                    TextField("Email", text: $account.email)
                        .textInputAutocapitalization(.never)
                    TextField("Nhãn", text: $account.label)
                    TextField("Ghi chú", text: $account.notes)
                }

                Section("Tokens") {
                    TextField("Access Token", text: $account.accessToken)
                        .textInputAutocapitalization(.never)
                    TextField("Client ID", text: Binding(
                        get: { account.clientId ?? "" },
                        set: { account.clientId = $0 }
                    ))
                    .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("Sửa tài khoản")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Huỷ") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu") {
                        store.updateAccount(account)
                        dismiss()
                    }
                }
            }
        }
    }
}
