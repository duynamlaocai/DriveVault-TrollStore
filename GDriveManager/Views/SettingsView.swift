import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AccountStore
    @State private var clientIdInput = ""
    @State private var showExportSheet = false
    @State private var showImportAlert = false
    @State private var importJSONText = ""
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Cấu hình Google OAuth (iOS)") {
                    TextField("Mặc định iOS OAuth Client ID", text: $clientIdInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Lưu Client ID") {
                        store.saveClientId(clientIdInput)
                        statusMessage = "Đã lưu Client ID vào Keychain."
                    }
                    Text("Tạo tại Google Cloud Console → APIs & Services → Credentials → OAuth Client ID (iOS), Bundle ID: com.olivia.gdrivemanager.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Bảo mật") {
                    Toggle("Khoá ứng dụng bằng Face ID / Passcode", isOn: $store.faceIDLockEnabled)
                }

                Section("Sao lưu & Khôi phục") {
                    Button {
                        showExportSheet = true
                    } label: {
                        Label("Xuất danh sách tài khoản (JSON)", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        importJSONText = ""
                        showImportAlert = true
                    } label: {
                        Label("Nhập danh sách tài khoản (JSON)", systemImage: "square.and.arrow.down")
                    }
                }

                Section("Thông tin thiết bị") {
                    LabeledContent("Ứng dụng", value: "DriveVault v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                    LabeledContent("Hệ điều hành", value: "iOS \(UIDevice.current.systemVersion)")
                    LabeledContent("Phân phối", value: "TrollStore IPA (arm64)")
                }
            }
            .navigationTitle("Cài đặt")
            .onAppear {
                clientIdInput = store.defaultClientId
            }
            .sheet(isPresented: $showExportSheet) {
                ShareSheet(activityItems: [store.exportAccountsJSON()])
            }
            .alert("Nhập JSON tài khoản", isPresented: $showImportAlert) {
                TextField("Dán JSON vào đây", text: $importJSONText)
                Button("Huỷ", role: .cancel) {}
                Button("Nhập") {
                    do {
                        try store.importAccountsJSON(importJSONText)
                        statusMessage = "Đã nhập tài khoản thành công."
                    } catch {
                        statusMessage = "JSON không hợp lệ: \(error.localizedDescription)"
                    }
                }
            }
            .alert("Thông báo", isPresented: Binding(
                get: { statusMessage != nil },
                set: { if !$0 { statusMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(statusMessage ?? "")
            }
        }
    }
}
