import Foundation
import SwiftUI
import UIKit

enum CheckSeverity: String, Codable {
    case pass = "PASS"
    case warn = "WARN"
    case fail = "FAIL"
}

struct BotCheckItem: Identifiable, Codable {
    let id: String
    let category: String
    let title: String
    let severity: CheckSeverity
    let detail: String
}

struct BotEvent: Identifiable, Codable {
    let id: String
    let timestamp: String
    let category: String
    let message: String
    let httpStatus: Int?
    let durationMs: Int?
}

struct BotFullReport: Codable {
    let generatedAt: String
    let appVersion: String
    let iosVersion: String
    let deviceModel: String
    let screenBounds: String
    let safeAreaInsets: String
    let orientation: String
    let summary: [String: Int]
    let checks: [BotCheckItem]
    let timeline: [BotEvent]
}

@MainActor
final class AppDiagnosticBot: ObservableObject {
    static let shared = AppDiagnosticBot()

    @Published var checks: [BotCheckItem] = []
    @Published var timeline: [BotEvent] = []
    @Published var lastExportURL: URL?

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    func record(category: String, message: String, httpStatus: Int? = nil, durationMs: Int? = nil) {
        let event = BotEvent(
            id: UUID().uuidString,
            timestamp: isoFormatter.string(from: Date()),
            category: category,
            message: message,
            httpStatus: httpStatus,
            durationMs: durationMs
        )
        timeline.insert(event, at: 0)
        if timeline.count > 100 { timeline.removeLast() }
    }

    func runFullAudit(api: ZaloAPIClient) {
        var results: [BotCheckItem] = []

        // 1. Kiểm tra Cấu hình Endpoint
        let endpoints: [(String, String)] = [
            ("generateQRURL", ZaloConfig.generateQRURL),
            ("waitingScanURL", ZaloConfig.waitingScanURL),
            ("waitingConfirmURL", ZaloConfig.waitingConfirmURL),
            ("getLoginInfoURL", ZaloConfig.getLoginInfoURL)
        ]

        for (name, raw) in endpoints {
            if raw.isEmpty {
                results.append(BotCheckItem(
                    id: "cfg_\(name)",
                    category: "CONFIG",
                    title: name,
                    severity: .fail,
                    detail: "Đang để trống — cần điền URL thật bắt từ Chrome DevTools."
                ))
            } else if let url = URL(string: raw), url.scheme == "https", url.host != nil {
                results.append(BotCheckItem(
                    id: "cfg_\(name)",
                    category: "CONFIG",
                    title: name,
                    severity: .pass,
                    detail: "Hợp lệ (\(url.host ?? ""))."
                ))
            } else {
                results.append(BotCheckItem(
                    id: "cfg_\(name)",
                    category: "CONFIG",
                    title: name,
                    severity: .fail,
                    detail: "Sai định dạng URL hoặc thiếu https://."
                ))
            }
        }

        // 2. Kiểm tra Cookie & Phiên
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        let zaloCookies = cookies.filter { $0.domain.contains("zalo.me") }
        let expiredCount = zaloCookies.filter { ($0.expiresDate ?? .distantFuture) < Date() }.count
        results.append(BotCheckItem(
            id: "session_cookies",
            category: "SESSION",
            title: "Cookie zalo.me",
            severity: zaloCookies.isEmpty ? .warn : (expiredCount > 0 ? .warn : .pass),
            detail: "Tổng: \(zaloCookies.count) cookie (hết hạn: \(expiredCount)). Đã ẩn giá trị token."
        ))

        // 3. Kiểm tra Trạng thái Logic App
        results.append(BotCheckItem(
            id: "logic_state",
            category: "LOGIC",
            title: "Trạng thái phiên & UI",
            severity: .pass,
            detail: "isLoggedIn=\(api.isLoggedIn), isLoading=\(api.isLoading), hasQR=\(api.qrImage != nil), chats=\(api.conversations.count), friends=\(api.friends.count)"
        ))

        // 4. Kiểm tra Giao diện & Màn hình
        let screen = UIScreen.main.bounds
        let insets = currentSafeAreaInsets()
        let isTinyWidth = screen.width < 320
        results.append(BotCheckItem(
            id: "ui_screen",
            category: "UI",
            title: "Kích thước & Safe Area",
            severity: isTinyWidth ? .warn : .pass,
            detail: "Screen: \(Int(screen.width))x\(Int(screen.height)) @\(Int(UIScreen.main.scale))x | SafeArea(T:\(Int(insets.top)), B:\(Int(insets.bottom)))"
        ))

        let contentSize = UIApplication.shared.preferredContentSizeCategory
        let isHugeFont = contentSize.isAccessibilityCategory
        results.append(BotCheckItem(
            id: "ui_font",
            category: "UI",
            title: "Cỡ chữ hệ thống (Dynamic Type)",
            severity: isHugeFont ? .warn : .pass,
            detail: isHugeFont ? "Đang bật cỡ chữ trợ năng lớn (\(contentSize.rawValue)) — cần kiểm tra tràn chữ." : "Bình thường (\(contentSize.rawValue))."
        ))

        // 5. Kiểm tra Lỗi mạng gần nhất
        let recentErrors = timeline.filter { ($0.httpStatus ?? 200) != 200 || $0.category == "ERROR" }
        results.append(BotCheckItem(
            id: "net_errors",
            category: "NETWORK",
            title: "Lỗi mạng / JSON gần đây",
            severity: recentErrors.isEmpty ? .pass : .fail,
            detail: recentErrors.isEmpty ? "Chưa ghi nhận lỗi mạng nào." : "Có \(recentErrors.count) lỗi. Gần nhất: \(recentErrors.first?.message ?? "")"
        ))

        self.checks = results
        record(category: "BOT", message: "Chạy kiểm tra toàn bộ: \(results.filter { $0.severity == .fail }.count) FAIL, \(results.filter { $0.severity == .warn }.count) WARN.")
    }

    func exportReportFile(api: ZaloAPIClient) -> URL? {
        runFullAudit(api: api)

        let screen = UIScreen.main.bounds
        let insets = currentSafeAreaInsets()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"

        let summary: [String: Int] = [
            "PASS": checks.filter { $0.severity == .pass }.count,
            "WARN": checks.filter { $0.severity == .warn }.count,
            "FAIL": checks.filter { $0.severity == .fail }.count
        ]

        let report = BotFullReport(
            generatedAt: isoFormatter.string(from: Date()),
            appVersion: version,
            iosVersion: UIDevice.current.systemVersion,
            deviceModel: UIDevice.current.model,
            screenBounds: "\(Int(screen.width))x\(Int(screen.height))",
            safeAreaInsets: "top:\(Int(insets.top)), bottom:\(Int(insets.bottom)), left:\(Int(insets.left)), right:\(Int(insets.right))",
            orientation: screen.width > screen.height ? "Landscape" : "Portrait",
            summary: summary,
            checks: checks,
            timeline: timeline
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        guard let data = try? encoder.encode(report) else {
            record(category: "ERROR", message: "Không encode được JSON báo cáo.")
            return nil
        }

        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let fileName = "ZaloNative_BotReport_\(df.string(from: Date())).json"
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try data.write(to: fileURL, options: .atomic)
            self.lastExportURL = fileURL
            record(category: "BOT", message: "Đã xuất file báo cáo: \(fileName)")
            return fileURL
        } catch {
            record(category: "ERROR", message: "Lỗi ghi file báo cáo: \(error.localizedDescription)")
            return nil
        }
    }

    private func currentSafeAreaInsets() -> UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
        return window?.safeAreaInsets ?? .zero
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
