import Foundation
import WebKit

@MainActor
final class WebSessionService {
    static let shared = WebSessionService()
    static let safariUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_1_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/120.0.6099.119 Mobile/15E148 Safari/604.1"

    private init() {}

    func clearAllWebCookies() async {
        let dataStore = WKWebsiteDataStore.default()
        let cookieStore = dataStore.httpCookieStore

        let cookies = await cookieStore.allCookies()
        for cookie in cookies {
            await cookieStore.deleteCookie(cookie)
        }

        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await dataStore.dataRecords(ofTypes: types)
        await dataStore.removeData(ofTypes: types, for: records)
    }

    func exportCurrentCookies() async -> [CodableCookie] {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        return cookies.compactMap { CodableCookie(httpCookie: $0) }
    }

    func restoreCookies(_ cookies: [CodableCookie]?) async {
        await clearAllWebCookies()
        guard let cookies else { return }
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        for item in cookies {
            if let httpCookie = item.toHTTPCookie() {
                await cookieStore.setCookie(httpCookie)
            }
        }
    }
}
