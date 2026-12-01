import Foundation
import UIKit

struct LogEntry: Identifiable {
    let id = UUID()
    let text: String
}

struct ZaloConversation: Identifiable {
    let id: String
    let name: String
    let lastMessage: String
    let time: String
}

struct ZaloFriend: Identifiable {
    let id: String
    let displayName: String
}

@MainActor
final class ZaloAPIClient: ObservableObject {
    @Published var isLoggedIn = false
    @Published var isLoading = false
    @Published var qrImage: UIImage?
    @Published var statusText = "Chưa tạo mã QR"
    @Published var debugLogs: [LogEntry] = []
    @Published var conversations: [ZaloConversation] = []
    @Published var friends: [ZaloFriend] = []

    private let session: URLSession
    private var pollingTask: Task<Void, Never>?

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 65
        self.session = URLSession(configuration: config)
        restoreSessionIfAvailable()
    }

    func log(_ message: String, category: String = "API", httpStatus: Int? = nil, durationMs: Int? = nil) {
        let ts = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        debugLogs.insert(LogEntry(text: "[\(ts)] \(message)"), at: 0)
        if debugLogs.count > 40 { debugLogs.removeLast() }
        AppDiagnosticBot.shared.record(
            category: category,
            message: message,
            httpStatus: httpStatus,
            durationMs: durationMs
        )
    }

    private func restoreSessionIfAvailable() {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        let hasZaloCookie = cookies.contains { $0.domain.contains("zalo.me") }
        if hasZaloCookie {
            isLoggedIn = true
            statusText = "Đã khôi phục phiên từ Cookie"
            log("Tìm thấy cookie zalo.me cũ -> tự động vào phiên.", category: "SESSION")
        }
    }

    private func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private func decodeBase64Image(_ raw: String) -> UIImage? {
        let clean: String
        if let range = raw.range(of: ";base64,") {
            clean = String(raw[range.upperBound...])
        } else {
            clean = raw
        }
        guard let data = Data(base64Encoded: clean, options: .ignoreUnknownCharacters) else {
            return nil
        }
        return UIImage(data: data)
    }

    private func checkZaloJSON(_ data: Data) -> (ok: Bool, json: [String: Any]?, errMsg: String?) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (false, nil, "JSON không hợp lệ")
        }
        if let errCode = json["error_code"] as? Int, errCode != 0 {
            let msg = (json["error_message"] as? String) ?? "error_code=\(errCode)"
            return (false, json, msg)
        }
        return (true, json, nil)
    }

    private func makeRequest(urlString: String, method: String = "POST", body: String? = nil) -> URLRequest? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(ZaloConfig.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(ZaloConfig.origin, forHTTPHeaderField: "Origin")
        req.setValue(ZaloConfig.referer, forHTTPHeaderField: "Referer")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if let body = body {
            req.httpBody = body.data(using: .utf8)
        }
        return req
    }

    func startQRLogin() {
        pollingTask?.cancel()
        qrImage = nil

        guard ZaloConfig.isConfigured else {
            statusText = "Chưa điền endpoint trong ZaloConfig.swift"
            log("BLOCKED: Cần điền generateQRURL / waitingScanURL / waitingConfirmURL.", category: "CONFIG")
            return
        }

        isLoading = true
        statusText = "Đang tạo mã QR..."
        pollingTask = Task {
            await runQRFlow()
        }
    }

    private func runQRFlow() async {
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            isLoading = false
            UIApplication.shared.isIdleTimerDisabled = false
        }

        guard let genReq = makeRequest(urlString: ZaloConfig.generateQRURL) else {
            log("URL generateQRURL không hợp lệ.", category: "ERROR")
            return
        }

        do {
            try Task.checkCancellation()

            // Bước 1: Tạo mã QR
            let t1 = Date()
            let (genData, genResp) = try await session.data(for: genReq)
            let genMs = Int(Date().timeIntervalSince(t1) * 1000)
            let genStatus = (genResp as? HTTPURLResponse)?.statusCode ?? -1
            let genCheck = checkZaloJSON(genData)
            log("generateQR HTTP \(genStatus) | ok=\(genCheck.ok)", category: genCheck.ok ? "API" : "ERROR", httpStatus: genStatus, durationMs: genMs)

            guard genStatus == 200, genCheck.ok,
                  let payload = genCheck.json?["data"] as? [String: Any],
                  let qrCodeID = payload["code"] as? String else {
                statusText = "Lỗi tạo QR: \(genCheck.errMsg ?? "HTTP \(genStatus)")"
                return
            }

            if let base64Img = payload["image"] as? String {
                self.qrImage = decodeBase64Image(base64Img)
            }

            statusText = "Dùng Zalo máy chính quét mã này"
            log("Đã tạo QR code=\(qrCodeID.prefix(8))...")

            let encodedBody = "code=\(formEncode(qrCodeID))"
            try Task.checkCancellation()

            // Bước 2: Chờ máy chính quét
            guard let scanReq = makeRequest(urlString: ZaloConfig.waitingScanURL, body: encodedBody) else { return }
            let t2 = Date()
            let (scanData, scanResp) = try await session.data(for: scanReq)
            let scanMs = Int(Date().timeIntervalSince(t2) * 1000)
            let scanStatus = (scanResp as? HTTPURLResponse)?.statusCode ?? -1
            let scanCheck = checkZaloJSON(scanData)
            log("waitingScan HTTP \(scanStatus) | ok=\(scanCheck.ok)", category: scanCheck.ok ? "API" : "ERROR", httpStatus: scanStatus, durationMs: scanMs)

            guard scanStatus == 200, scanCheck.ok else {
                statusText = "QR hết hạn hoặc lỗi quét: \(scanCheck.errMsg ?? "HTTP \(scanStatus)")"
                return
            }

            statusText = "Đã quét! Bấm Đăng nhập trên máy chính..."
            try Task.checkCancellation()

            // Bước 3: Chờ máy chính bấm đồng ý
            guard let confirmReq = makeRequest(urlString: ZaloConfig.waitingConfirmURL, body: encodedBody) else { return }
            let t3 = Date()
            let (confirmData, confirmResp) = try await session.data(for: confirmReq)
            let confirmMs = Int(Date().timeIntervalSince(t3) * 1000)
            let confirmStatus = (confirmResp as? HTTPURLResponse)?.statusCode ?? -1
            let confirmCheck = checkZaloJSON(confirmData)
            log("waitingConfirm HTTP \(confirmStatus) | ok=\(confirmCheck.ok)", category: confirmCheck.ok ? "API" : "ERROR", httpStatus: confirmStatus, durationMs: confirmMs)

            guard confirmStatus == 200, confirmCheck.ok else {
                statusText = "Từ chối hoặc lỗi xác nhận: \(confirmCheck.errMsg ?? "HTTP \(confirmStatus)")"
                return
            }

            // Bước 4: Đổi cookie lấy phiên chat
            if !ZaloConfig.getLoginInfoURL.isEmpty,
               let infoReq = makeRequest(urlString: ZaloConfig.getLoginInfoURL, method: "GET") {
                try Task.checkCancellation()
                let t4 = Date()
                let (infoData, infoResp) = try await session.data(for: infoReq)
                let infoMs = Int(Date().timeIntervalSince(t4) * 1000)
                let infoStatus = (infoResp as? HTTPURLResponse)?.statusCode ?? -1
                let infoCheck = checkZaloJSON(infoData)
                log("getLoginInfo HTTP \(infoStatus) | ok=\(infoCheck.ok) | \(infoData.count) bytes", category: infoCheck.ok ? "API" : "ERROR", httpStatus: infoStatus, durationMs: infoMs)

                guard infoStatus == 200, infoCheck.ok else {
                    statusText = "Lỗi lấy phiên: \(infoCheck.errMsg ?? "HTTP \(infoStatus)")"
                    return
                }
            }

            self.isLoggedIn = true
            self.statusText = "Đăng nhập thành công"
        } catch is CancellationError {
            log("Đã hủy luồng QR cũ.", category: "API")
        } catch {
            log("Lỗi mạng: \(error.localizedDescription)", category: "ERROR")
            statusText = "Lỗi kết nối"
        }
    }

    func logout() {
        pollingTask?.cancel()
        isLoading = false
        UIApplication.shared.isIdleTimerDisabled = false
        if let cookies = HTTPCookieStorage.shared.cookies {
            for cookie in cookies {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
        isLoggedIn = false
        qrImage = nil
        statusText = "Đã đăng xuất"
        log("Đã xóa toàn bộ Cookie Jar.", category: "SESSION")
    }
}
