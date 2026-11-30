import SwiftUI
import WebKit

struct WebDriveView: View {
    @EnvironmentObject var store: AccountStore
    @State private var reloadTrigger = UUID()
    @State private var resetAlert = false
    @State private var webViewRef: WKWebView?
    @State private var isSwitchingSession = false

    var body: some View {
        NavigationStack {
            ZStack {
                DriveWebViewRepresentable(reloadTrigger: reloadTrigger, webViewRef: $webViewRef)
                    .ignoresSafeArea(edges: .bottom)

                if isSwitchingSession {
                    ProgressView("Đang chuyển phiên tài khoản...")
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .navigationTitle("Web Drive")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.accounts.isEmpty {
                        Menu {
                            ForEach(store.accounts) { acc in
                                Button {
                                    store.selectAccount(acc)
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
                    Task {
                        isSwitchingSession = true
                        await WebSessionService.shared.clearAllWebCookies()
                        reloadTrigger = UUID()
                        isSwitchingSession = false
                    }
                }
            } message: {
                Text("Thao tác này sẽ xoá cookie trình duyệt trong app để bạn đăng nhập tài khoản Google khác.")
            }
            .task(id: store.activeAccountId) {
                guard let account = store.activeAccount, account.hasWebSession else { return }
                isSwitchingSession = true
                await WebSessionService.shared.restoreCookies(account.webCookies)
                reloadTrigger = UUID()
                isSwitchingSession = false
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
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = WebSessionService.safariUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.uiDelegate = context.coordinator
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

    final class Coordinator: NSObject, WKUIDelegate {
        var lastTrigger: UUID
        init(lastTrigger: UUID) {
            self.lastTrigger = lastTrigger
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}
