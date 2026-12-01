import SwiftUI

struct ContentView: View {
    @StateObject private var api = ZaloAPIClient()

    var body: some View {
        Group {
            if api.isLoggedIn {
                MainTabView(api: api)
            } else {
                LoginQRView(api: api)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct LoginQRView: View {
    @ObservedObject var api: ZaloAPIClient
    @State private var showLogs = false
    @State private var showBot = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    Text("Đăng nhập bằng mã QR")
                        .font(.title2.bold())
                        .padding(.top, 12)

                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.white)
                            .frame(maxWidth: 220)
                            .aspectRatio(1, contentMode: .fit)

                        if let img = api.qrImage {
                            Image(uiImage: img)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .padding(14)
                                .frame(maxWidth: 220)
                                .aspectRatio(1, contentMode: .fit)
                        } else if api.isLoading {
                            ProgressView()
                                .tint(.black)
                        } else {
                            Text("Chưa có mã QR")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                    }

                    Text(api.statusText)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)

                    Button(action: { api.startQRLogin() }) {
                        HStack(spacing: 8) {
                            if api.isLoading {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(api.isLoading ? "Đang xử lý..." : "Tạo mã đăng nhập")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(api.isLoading ? Color.blue.opacity(0.6) : Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(api.isLoading)
                    .padding(.horizontal, 24)

                    Toggle("Hiện log kết nối", isOn: $showLogs)
                        .font(.subheadline)
                        .padding(.horizontal, 24)

                    if showLogs {
                        VStack(alignment: .leading, spacing: 4) {
                            if api.debugLogs.isEmpty {
                                Text("Chưa có log.")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.gray)
                            } else {
                                ForEach(api.debugLogs) { entry in
                                    Text(entry.text)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(.green)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        .padding(10)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(10)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 24)
            }
            .navigationTitle("ZaloNative")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Bot QA") { showBot = true }
                }
            }
            .sheet(isPresented: $showBot) {
                DiagnosticBotSheet(api: api)
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct MainTabView: View {
    @ObservedObject var api: ZaloAPIClient
    @State private var showBot = false

    var body: some View {
        TabView {
            NavigationView {
                List(api.conversations) { chat in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(chat.name)
                                .font(.headline)
                                .lineLimit(1)
                            Spacer()
                            Text(chat.time)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Text(chat.lastMessage)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 2)
                }
                .overlay {
                    if api.conversations.isEmpty {
                        Text("Chưa đồng bộ hội thoại")
                            .foregroundColor(.secondary)
                    }
                }
                .navigationTitle("Tin nhắn")
            }
            .navigationViewStyle(.stack)
            .tabItem {
                Label("Tin nhắn", systemImage: "message.fill")
            }

            NavigationView {
                List(api.friends) { friend in
                    Text(friend.displayName)
                        .lineLimit(1)
                }
                .overlay {
                    if api.friends.isEmpty {
                        Text("Chưa tải danh bạ")
                            .foregroundColor(.secondary)
                    }
                }
                .navigationTitle("Danh bạ")
            }
            .navigationViewStyle(.stack)
            .tabItem {
                Label("Danh bạ", systemImage: "person.2.fill")
            }

            NavigationView {
                List {
                    Section("Chẩn đoán") {
                        Button("Mở Bot Kiểm Tra (Xuất file)") {
                            showBot = true
                        }
                    }
                    Section {
                        Button("Đăng xuất", role: .destructive) {
                            api.logout()
                        }
                    }
                }
                .navigationTitle("Cá nhân")
                .sheet(isPresented: $showBot) {
                    DiagnosticBotSheet(api: api)
                }
            }
            .navigationViewStyle(.stack)
            .tabItem {
                Label("Cá nhân", systemImage: "person.circle.fill")
            }
        }
    }
}

struct DiagnosticBotSheet: View {
    @ObservedObject var api: ZaloAPIClient
    @ObservedObject var bot = AppDiagnosticBot.shared
    @Environment(\.dismiss) private var dismiss
    @State private var shareURL: URL?
    @State private var showShareSheet = false

    var body: some View {
        NavigationView {
            List {
                Section("Hành động") {
                    Button {
                        bot.runFullAudit(api: api)
                    } label: {
                        Label("Chạy kiểm tra toàn bộ", systemImage: "stethoscope")
                    }

                    Button {
                        if let url = bot.exportReportFile(api: api) {
                            shareURL = url
                            showShareSheet = true
                        }
                    } label: {
                        Label("Xuất file báo cáo (.json)", systemImage: "square.and.arrow.up")
                    }
                }

                Section("Kết quả kiểm tra (\(bot.checks.count))") {
                    if bot.checks.isEmpty {
                        Text("Bấm 'Chạy kiểm tra toàn bộ' để bắt đầu.")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(bot.checks) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("[\(item.severity.rawValue)] \(item.title)")
                                        .font(.headline)
                                        .foregroundColor(color(for: item.severity))
                                    Spacer()
                                    Text(item.category)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Text(item.detail)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section("Dòng thời gian sự kiện (\(bot.timeline.count))") {
                    ForEach(bot.timeline.prefix(25)) { ev in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("[\(ev.category)] \(ev.message)")
                                .font(.system(size: 12, design: .monospaced))
                            Text(ev.timestamp)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Bot Kiểm Tra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                bot.runFullAudit(api: api)
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = shareURL {
                    ShareSheet(items: [url])
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func color(for severity: CheckSeverity) -> Color {
        switch severity {
        case .pass: return .green
        case .warn: return .orange
        case .fail: return .red
        }
    }
}
