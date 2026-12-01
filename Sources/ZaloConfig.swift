import Foundation

enum ZaloConfig {
    static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    static let origin = "https://id.zalo.me"
    static let referer = "https://id.zalo.me/"

    // UNVERIFIED: Điền đúng endpoint bắt được từ tab Network khi mở https://chat.zalo.me/
    static let generateQRURL = ""       // VD: https://id.zalo.me/account/authen/qr/generate
    static let waitingScanURL = ""      // VD: https://id.zalo.me/account/authen/qr/waiting-scan
    static let waitingConfirmURL = ""   // VD: https://id.zalo.me/account/authen/qr/waiting-confirm
    static let getLoginInfoURL = ""     // VD: https://wpa.chat.zalo.me/api/login/getLoginInfo?...
    static let getFriendsURL = ""       // Endpoint lấy danh bạ sau khi có zpw_sek

    static var isConfigured: Bool {
        !generateQRURL.isEmpty && !waitingScanURL.isEmpty && !waitingConfirmURL.isEmpty
    }
}
