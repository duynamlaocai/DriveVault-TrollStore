# DriveVault (GDriveManager) — TrollStore iOS 16+

Ứng dụng iOS (SwiftUI) quản lý nhiều tài khoản Google Drive, tương thích **iOS 16.0+** (iPhone 14 Pro Max iOS 16.1.1) cài qua **TrollStore**.

## Tính năng chính
- **Quản lý nhiều tài khoản Google Drive**: Lưu trữ an toàn trong iOS Keychain, phân loại nhãn/màu sắc, theo dõi dung lượng (Used / Total).
- **Đăng nhập Google OAuth 2.0 (PKCE)** tách biệt phiên (`prefersEphemeralWebBrowserSession`), không bị ghi đè cookie giữa các tài khoản; tự động làm mới Access Token qua Refresh Token.
- **Nhập Token thủ công** (Access Token / Refresh Token) hoặc lưu hồ sơ tài khoản.
- **Trình duyệt Google Drive**: Xem thư mục, tìm kiếm tệp, tạo thư mục, tải lên từ ứng dụng Tệp (Files), tải xuống & chia sẻ, xoá vào thùng rác.
- **Web Drive tích hợp**: Mở `drive.google.com` trong app với nút xoá phiên/cookie nhanh để chuyển tài khoản.
- **Bảo mật**: Khoá app bằng Face ID / Passcode và sao lưu/khôi phục JSON.
