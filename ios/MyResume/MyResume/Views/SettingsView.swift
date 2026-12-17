import SwiftUI

/// 设置页（本地版）：数据备份入口、清空数据、关于。
/// 本地版无服务端地址、无账号体系——所有数据都在本机 SQLite。
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var path: NavigationPath
    @State private var showClearConfirm = false
    @State private var cleared = false
    @State private var error: String?

    /// 从 Info.plist 动态读取版本，避免每次发版改代码。
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build)) · 本地版"
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error { Section { ErrorBanner(message: error) } }

                Section {
                    Button {
                        dismiss()
                        path.append(Route.admin)
                    } label: {
                        Label("数据备份与迁移", systemImage: "externaldrive")
                    }
                } footer: {
                    Text("导出或导入整库备份（含全部简历、版本与证件照），用于备份或换机迁移。")
                }

                Section {
                    Button("清空全部数据", role: .destructive) {
                        showClearConfirm = true
                    }
                } footer: {
                    Text("删除本机保存的所有简历、版本与证件照，不可撤销。建议先导出备份。")
                }

                Section("关于") {
                    LabeledContent("版本", value: versionText)
                    LabeledContent("数据存储", value: "仅本机，不联网")
                    Text("全部数据保存在此设备的 App 沙盒内，应用不会向任何服务器发送简历内容。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .alert("清空全部数据？", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认清空", role: .destructive) {
                    Task {
                        do {
                            try await BackupService.clearAll()
                            cleared = true
                        } catch {
                            self.error = errorMessage(error)
                        }
                    }
                }
            } message: {
                Text("本机的所有简历、版本与证件照都会被永久删除，且无法恢复。")
            }
            .alert("已清空", isPresented: $cleared) {
                Button("知道了") { dismiss() }
            } message: {
                Text("本地数据已全部删除。")
            }
        }
    }
}
