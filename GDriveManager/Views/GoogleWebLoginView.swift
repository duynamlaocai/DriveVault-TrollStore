import SwiftUI
import WebKit

struct GoogleWebLoginView: View {
    @EnvironmentObject var store: AccountStore
    @Environment(\.dismiss) var dismiss

    let label: String
    let colorHex: String

    @State private var isReady = false
    @State private var isSaving = false
    @State private var detectedEmail = ""
    @State private var showConfirmSave = false
    @State private var webViewRef: WKWebView?
    @State private var currentURLString = ""

    var body: some View {
        NavigationStack {
            ZStack {
                if isReady {
                    GoogleLoginWebViewRepresentable(
                        webViewRef: $webViewRef,
                        currentURLString: $currentURLString,
                        onDriveReached: { email in
                            if !isSaving && !showConfirmSave {
                                detectedEmail = email
                                showConfirmSave = true
                            }
                        }
                    )
                } else {
                    ProgressView("Đang chuẩn bị phiên đăng nhập sạch...")
                }
            }
            .navigationTitle("Đăng nhập Google")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Huỷ") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu tài khoản") {
                        Task { await extractAndPromptSave() }
                    }
                    .fontWeight(.semibold)
                    .disabled(!isReady || isSaving)
                }
            }
            .task {
                await WebSessionService.shared.clearAllWebCookies()
                isReady = true
            }
            .alert("Lưu tài khoản Google", isPresented: $showConfirmSave) {
                TextField("Email Google (VD: ten@gmail.com)", text: $detectedEmail)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                Button("Tiếp tục đăng nhập", role: .cancel) {}
                Button("Lưu ngay") {
                    Task { await saveSession() }
                }
            } message: {
                Text("Đã phát hiện phiên đăng nhập Google. Xác nhận email để lưu vào DriveVault.")
            }
        }
    }

    private func extractAndPromptSave() async {
        guard let webView = webViewRef else {
            showConfirmSave = true
            return
        }
        let js = """
        (function() {
            var m = document.body ? document.body.innerText.match(/[a-zA-Z0-9._%+-]+@gmail\\.com/) : null;
            if (m) return m[0];
            var els = document.querySelectorAll('[aria-label*="@"]');
            for (var i = 0; i < els.length; i++) {
                var match = els[i].getAttribute('aria-label').match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}/);
                if (match) return match[0];
            }
            return '';
        })();
        """
        let email = (try? await webView.evaluateJavaScript(js) as? String) ?? ""
        detectedEmail = email
        showConfirmSave = true
    }

    private func saveSession() async {
        isSaving = true
        let cookies = await WebSessionService.shared.exportCurrentCookies()
        store.addWebSessionAccount(
            email: detectedEmail,
            displayName: detectedEmail.components(separatedBy: "@").first ?? "Google Drive",
            label: label,
            colorHex: colorHex,
            cookies: cookies
        )
        isSaving = false
        dismiss()
    }
}

private struct GoogleLoginWebViewRepresentable: UIViewRepresentable {
    @Binding var webViewRef: WKWebView?
    @Binding var currentURLString: String
    let onDriveReached: (String) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = WebSessionService.safariUserAgent
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator

        if let url = URL(string: "https://accounts.google.com/ServiceLogin?continue=https://drive.google.com") {
            webView.load(URLRequest(url: url))
        }
        DispatchQueue.main.async {
            self.webViewRef = webView
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(currentURLString: $currentURLString, onDriveReached: onDriveReached)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var currentURLString: String
        let onDriveReached: (String) -> Void
        private var didNotify = false

        init(currentURLString: Binding<String>, onDriveReached: @escaping (String) -> Void) {
            self._currentURLString = currentURLString
            self.onDriveReached = onDriveReached
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let urlStr = webView.url?.absoluteString ?? ""
            currentURLString = urlStr
            if urlStr.contains("drive.google.com"), !didNotify {
                didNotify = true
                let js = """
                (function() {
                    var m = document.body ? document.body.innerText.match(/[a-zA-Z0-9._%+-]+@gmail\\.com/) : null;
                    if (m) return m[0];
                    var els = document.querySelectorAll('[aria-label*="@"]');
                    for (var i = 0; i < els.length; i++) {
                        var match = els[i].getAttribute('aria-label').match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}/);
                        if (match) return match[0];
                    }
                    return '';
                })();
                """
                webView.evaluateJavaScript(js) { result, _ in
                    let email = (result as? String) ?? ""
                    DispatchQueue.main.async {
                        self.onDriveReached(email)
                    }
                }
            }
        }
    }
}
