import SwiftUI
import UniformTypeIdentifiers

/// 数据备份页，对应 Web 的 AdminPage。仅管理员可见（入口由 AppState.isAdmin 控制，接口侧另有校验）。
/// 导出整库 → 系统分享保存；导入 → 选 .sqlite → 校验摘要 → 二次确认覆盖 → 重新登录。
struct AdminBackupView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var error: String?
    @State private var shareURL: URL?
    @State private var showImporter = false
    @State private var pending: (url: URL, data: Data, summary: SnapshotSummary)?
    @State private var signedOut = false

    var body: some View {
        Form {
            if let error { Section { ErrorBanner(message: error) } }

            Section {
                Button {
                    Task { await exportBackup() }
                } label: {
                    HStack {
                        Label("导出备份", systemImage: "square.and.arrow.up")
                        Spacer()
                        if busy { ProgressView() }
                    }
                }
                .disabled(busy)
            } header: {
                Text("导出整库")
            } footer: {
                Text("下载包含全部账号、简历、版本与证件照的 .sqlite 文件，可用于备份或换机迁移。iOS 上通过系统分享面板保存到「文件」App。")
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Label("选择备份文件（.sqlite）", systemImage: "folder")
                }
                .disabled(busy)
            } header: {
                Text("导入整库")
            } footer: {
                Text("选择之前导出的 .sqlite 文件，校验通过后会先展示内容摘要，确认后才真正覆盖。此操作不可撤销。")
            }
        }
        .navigationTitle("数据备份")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showImporter) {
            DocumentPicker(types: [UTType(filenameExtension: "sqlite")!, .data]) { url in
                Task { await validate(url) }
            }
        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil },
            set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .alert("确认导入这份备份？", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        )) {
            Button("取消", role: .cancel) { pending = nil }
            Button("确认覆盖", role: .destructive) { if let p = pending { Task { await importBackup(p) } } }
        } message: {
            if let p = pending {
                Text("将用文件里的内容整体覆盖当前库：账号 \(p.summary.users) 个、简历 \(p.summary.resumes) 份、版本 \(p.summary.versions) 条、证件照 \(p.summary.photos) 张。当前数据会被替换，此操作不可撤销。导入后需要重新登录。")
            }
        }
        .alert("导入成功", isPresented: $signedOut) {
            Button("知道了") { dismiss() }
        } message: {
            Text("备份已导入，会话已失效，请重新登录。")
        }
    }

    private func exportBackup() async {
        busy = true
        error = nil
        do {
            let (data, filename) = try await BackupService.download()
            shareURL = FileSharing.temporaryFile(data: data, suggestedName: filename)
        } catch {
            self.error = errorMessage(error)
        }
        busy = false
    }

    private func validate(_ url: URL) async {
        busy = true
        error = nil
        do {
            let data = try Data(contentsOf: url)
            let summary = try await BackupService.validate(fileData: data)
            pending = (url, data, summary)
        } catch {
            self.error = errorMessage(error)
        }
        busy = false
    }

    private func importBackup(_ p: (url: URL, data: Data, summary: SnapshotSummary)) async {
        busy = true
        error = nil
        do {
            _ = try await BackupService.import(fileData: p.data)
            pending = nil
            // 会话随库一起被还原，清空本地状态并回登录页
            await appState.logout()
            signedOut = true
        } catch {
            self.error = errorMessage(error)
            pending = nil
        }
        busy = false
    }
}
