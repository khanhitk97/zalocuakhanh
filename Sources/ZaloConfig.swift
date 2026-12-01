import Foundation

enum ZaloConfig {
    static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    static let origin = "https://id.zalo.me"
    static let referer = "https://id.zalo.me/"

    // Đã điền đúng 4 endpoint bắt được từ Console
    static let generateQRURL = "https://id.zalo.me/account/authen/qr/generate"
    static let waitingScanURL = "https://id.zalo.me/account/authen/qr/waiting-scan"
    static let waitingConfirmURL = "https://id.zalo.me/account/authen/qr/waiting-confirm"
    static let getLoginInfoURL = "https://id.zalo.me/account/logininfo"
    static let getFriendsURL = ""

    static var isConfigured: Bool {
        !generateQRURL.isEmpty && !waitingScanURL.isEmpty && !waitingConfirmURL.isEmpty
    }
}
