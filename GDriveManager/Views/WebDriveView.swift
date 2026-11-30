import SwiftUI
import WebKit

struct WebDriveView: View {
    @State private var reloadTrigger = UUID()
    @State private var resetAlert = false
    @State private var webViewRef: WKWebView?

    var body: some View {
        NavigationStack {
            DriveWebViewRepresentable(reloadTrigger: reloadTrigger, webViewRef: $webViewRef)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Web Drive")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            webViewRef?.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        Button {
                            resetAlert = true
                        } label: {
                            Image(systemName: "person.2.gobackward")
                        }
                    }
                }
                .alert("Đổi tài khoản Web Drive?", isPresented: $resetAlert) {
                    Button("Huỷ", role: .cancel) {}
                    Button("Xoá phiên & Đăng nhập lại", role: .destructive) {
                        clearWebSession()
                    }
                } message: {
                    Text("Thao tác này sẽ xoá cookie trình duyệt trong app để bạn đăng nhập tài khoản Google khác.")
                }
        }
    }

    private func clearWebSession() {
        let dataStore = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.fetchDataRecords(ofTypes: types) { records in
            dataStore.removeData(ofTypes: types, for: records) {
                DispatchQueue.main.async {
                    reloadTrigger = UUID()
                }
            }
        }
    }
}

struct DriveWebViewRepresentable: UIViewRepresentable {
    let reloadTrigger: UUID
    @Binding var webViewRef: WKWebView?

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        if let url = URL(string: "https://drive.google.com") {
            webView.load(URLRequest(url: url))
        }
        DispatchQueue.main.async {
            self.webViewRef = webView
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastTrigger != reloadTrigger {
            context.coordinator.lastTrigger = reloadTrigger
            if let url = URL(string: "https://drive.google.com") {
                uiView.load(URLRequest(url: url))
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(lastTrigger: reloadTrigger)
    }

    final class Coordinator {
        var lastTrigger: UUID
        init(lastTrigger: UUID) {
            self.lastTrigger = lastTrigger
        }
    }
}
