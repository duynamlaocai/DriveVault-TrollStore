import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AccountStore

    var body: some View {
        ZStack {
            TabView {
                AccountsView()
                    .tabItem {
                        Label("Tài khoản", systemImage: "person.2.fill")
                    }

                DriveBrowserView()
                    .tabItem {
                        Label("Drive", systemImage: "externaldrive.fill")
                    }

                WebDriveView()
                    .tabItem {
                        Label("Web Drive", systemImage: "globe")
                    }

                SettingsView()
                    .tabItem {
                        Label("Cài đặt", systemImage: "gearshape.fill")
                    }
            }

            if store.isLocked {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.blue)
                    Text("DriveVault đã khoá")
                        .font(.title2.bold())
                    Button("Mở khoá bằng Face ID") {
                        store.authenticateWithBiometrics()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.ultraThickMaterial)
                .onAppear {
                    store.authenticateWithBiometrics()
                }
            }
        }
        .alert("Thông báo", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
