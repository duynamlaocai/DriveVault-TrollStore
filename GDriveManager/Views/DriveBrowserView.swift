import SwiftUI
import UniformTypeIdentifiers

struct DriveBrowserView: View {
    @EnvironmentObject var store: AccountStore
    @State private var files: [DriveFile] = []
    @State private var folderStack: [(id: String, name: String)] = [("root", "Drive của tôi")]
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var showFileImporter = false
    @State private var shareURL: URL?
    @State private var localError: String?

    private var currentFolder: (id: String, name: String) {
        folderStack.last ?? ("root", "Drive của tôi")
    }

    var body: some View {
        NavigationStack {
            Group {
                if let account = store.activeAccount {
                    if !account.hasOAuthToken {
                        VStack(spacing: 12) {
                            Image(systemName: "key.slash")
                                .font(.system(size: 44))
                                .foregroundStyle(.orange)
                            Text("Tài khoản \(account.displayName) chưa có OAuth Token")
                                .font(.headline)
                                .multilineTextAlignment(.center)
                            Text("Hãy đăng nhập Google OAuth ở tab Tài khoản hoặc chuyển sang tab Web Drive để dùng trình duyệt.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                    } else {
                        List {
                            if folderStack.count > 1 {
                                Button {
                                    folderStack.removeLast()
                                    Task { await loadFiles() }
                                } label: {
                                    Label("Quay lại thư mục trước", systemImage: "arrow.uturn.backward")
                                        .foregroundStyle(.blue)
                                }
                            }

                            if files.isEmpty && !isLoading {
                                Text("Thư mục trống hoặc không tìm thấy tệp.")
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(files) { file in
                                    Button {
                                        if file.isFolder {
                                            folderStack.append((file.id, file.name))
                                            Task { await loadFiles() }
                                        } else {
                                            Task { await downloadAndShare(file) }
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: file.systemImageName)
                                                .font(.title3)
                                                .foregroundStyle(file.isFolder ? .amber : .blue)
                                                .frame(width: 28)

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(file.name)
                                                    .font(.body)
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(file.formattedSize)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if file.isFolder {
                                                Image(systemName: "chevron.right")
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                            } else {
                                                Image(systemName: "arrow.down.circle")
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            Task { await trash(file) }
                                        } label: {
                                            Label("Xoá", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                        .refreshable {
                            await loadFiles()
                        }
                        .searchable(text: $searchText, prompt: "Tìm tệp trên Drive")
                        .onSubmit(of: .search) {
                            Task { await loadFiles() }
                        }
                        .onChange(of: searchText) { newValue in
                            if newValue.isEmpty {
                                Task { await loadFiles() }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.questionmark")
                            .font(.system(size: 46))
                            .foregroundStyle(.secondary)
                        Text("Chưa chọn tài khoản")
                            .font(.headline)
                        Text("Hãy thêm hoặc chọn một tài khoản ở tab Tài khoản.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
            }
            .navigationTitle(currentFolder.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.accounts.isEmpty {
                        Menu {
                            ForEach(store.accounts) { acc in
                                Button {
                                    store.selectAccount(acc)
                                    folderStack = [("root", "Drive của tôi")]
                                    Task { await loadFiles() }
                                } label: {
                                    HStack {
                                        Text(acc.displayName)
                                        if acc.id == store.activeAccountId {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "person.circle.fill")
                                Text(store.activeAccount?.displayName ?? "Chọn")
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if store.activeAccount?.hasOAuthToken == true {
                        Button {
                            showNewFolderAlert = true
                        } label: {
                            Image(systemName: "folder.badge.plus")
                        }
                        Button {
                            showFileImporter = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .overlay {
                if isLoading {
                    ProgressView()
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .alert("Tạo thư mục mới", isPresented: $showNewFolderAlert) {
                TextField("Tên thư mục", text: $newFolderName)
                Button("Huỷ", role: .cancel) { newFolderName = "" }
                Button("Tạo") {
                    let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    newFolderName = ""
                    if !name.isEmpty {
                        Task { await createFolder(name: name) }
                    }
                }
            }
            .alert("Lỗi", isPresented: Binding(
                get: { localError != nil },
                set: { if !$0 { localError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(localError ?? "")
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    Task { await upload(fileURL: url) }
                }
            }
            .sheet(isPresented: Binding(
                get: { shareURL != nil },
                set: { if !$0 { shareURL = nil } }
            )) {
                if let url = shareURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .task(id: store.activeAccountId) {
                folderStack = [("root", "Drive của tôi")]
                await loadFiles()
            }
        }
    }

    private func loadFiles() async {
        guard let account = store.activeAccount, account.hasOAuthToken else {
            files = []
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let token = try await store.validAccessToken(for: account.id)
            files = try await GoogleDriveService.shared.listFiles(
                accessToken: token,
                folderId: currentFolder.id,
                query: searchText
            )
        } catch {
            localError = error.localizedDescription
        }
    }

    private func createFolder(name: String) async {
        guard let account = store.activeAccount else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let token = try await store.validAccessToken(for: account.id)
            _ = try await GoogleDriveService.shared.createFolder(accessToken: token, name: name, parentId: currentFolder.id)
            await loadFiles()
        } catch {
            localError = error.localizedDescription
        }
    }

    private func upload(fileURL: URL) async {
        guard let account = store.activeAccount else { return }
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }

        isLoading = true
        defer { isLoading = false }
        do {
            let token = try await store.validAccessToken(for: account.id)
            _ = try await GoogleDriveService.shared.uploadFile(accessToken: token, fileURL: fileURL, parentId: currentFolder.id)
            await loadFiles()
        } catch {
            localError = error.localizedDescription
        }
    }

    private func downloadAndShare(_ file: DriveFile) async {
        guard let account = store.activeAccount else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let token = try await store.validAccessToken(for: account.id)
            let localURL = try await GoogleDriveService.shared.downloadFile(accessToken: token, file: file)
            shareURL = localURL
        } catch {
            localError = error.localizedDescription
        }
    }

    private func trash(_ file: DriveFile) async {
        guard let account = store.activeAccount else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let token = try await store.validAccessToken(for: account.id)
            try await GoogleDriveService.shared.trashFile(accessToken: token, fileId: file.id)
            await loadFiles()
        } catch {
            localError = error.localizedDescription
        }
    }
}

private extension Color {
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
