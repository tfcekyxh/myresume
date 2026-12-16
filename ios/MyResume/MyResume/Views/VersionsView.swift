import SwiftUI

/// 版本记录页，对应 Web 的 VersionsPage。
/// 顶部固定「当前草稿」；历史版本可查看 / 恢复 / 删除；管理员可发送到邮箱。
struct VersionsView: View {
    @Binding var path: NavigationPath
    let resumeId: String
    let title: String

    @State private var resume: ResumeRecord?
    @State private var versions: [VersionSummary] = []
    @State private var state: AsyncState = .idle
    @State private var error: String?
    @State private var viewingDraft = false
    @State private var viewingVersion: VersionDetail?
    @State private var restoreTarget: VersionSummary?
    @State private var deleteTarget: VersionSummary?
    @State private var toastMessage: String?
    @State private var shareURL: URL?

    init(resumeId: String, title: String, path: Binding<NavigationPath>) {
        self.resumeId = resumeId
        self.title = title
        self._path = path
    }

    var body: some View {
        Group {
            if state == .busy || state == .idle {
                LoadingView()
            } else {
                listContent
            }
        }
        .task { await load() }
        .sheet(isPresented: $viewingDraft) {
            if let resume {
                ResumeReadonlyView(data: resume.data, photoBase64: draftPhoto,
                                   title: "当前草稿（\(resume.hasUnsavedChanges ? "未存档" : "已存档")）")
            }
        }
        .sheet(item: $viewingVersion) { version in
            ResumeReadonlyView(data: version.snapshot, photoBase64: version.photo?.data,
                               title: "版本快照 · \(DateFormatting.display(version.createdAt))")
        }
        .alert("恢复到这个版本？", isPresented: Binding(
            get: { restoreTarget != nil }, set: { if !$0 { restoreTarget = nil } }
        )) {
            Button("取消", role: .cancel) {}
            Button("确认恢复", role: .destructive) { if let t = restoreTarget { Task { await restore(t) } } }
        } message: {
            Text("当前草稿的内容与照片会被这个版本覆盖，且不会自动保存成新版本。此操作不可撤销。")
        }
        .alert("删除这个版本？", isPresented: Binding(
            get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) {}
            Button("确认删除", role: .destructive) { if let t = deleteTarget { Task { await delete(t) } } }
        } message: {
            Text("只删除该条版本记录，不影响当前草稿与其他版本。此操作不可撤销。")
        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil }, set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                Text(toastMessage)
                    .font(.subheadline)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.black.opacity(0.8))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(.bottom, 20)
                    .transition(.opacity)
            }
        }
    }

    private var draftPhoto: String? {
        // 草稿照片由只读视图按需加载；这里简化为 nil，由 ResumeReadonlyView 兜底占位
        nil
    }

    private var listContent: some View {
        List {
            if let error { Section { ErrorBanner(message: error) } }

            // 当前草稿
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text("当前草稿").font(.body)
                            if let resume {
                                Text(resume.hasUnsavedChanges ? "未存档" : "已存档")
                                    .font(.caption2)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(resume.hasUnsavedChanges ? Color.accentColor : Color.secondary.opacity(0.2))
                                    .foregroundStyle(resume.hasUnsavedChanges ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                        }
                        if let resume {
                            Text("最后保存于 \(DateFormatting.display(resume.updatedAt))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("查看") { viewingDraft = true }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("versions.viewDraft")
                }
            }

            // 历史版本
            Section("历史版本") {
                if versions.isEmpty {
                    Text("还没有存档版本。在编辑页点「存档」可以把当前草稿存成一个只读版本，用于回滚。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(versions) { version in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(DateFormatting.display(version.createdAt)).font(.body)
                                Text(version.note ?? "（无备注）").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            Button("查看") { Task { await loadVersion(version) } }
                            .accessibilityIdentifier("versions.view.\(version.id)")
                            Button("导出 Word") { Task { await exportVersion(version) } }
                            .accessibilityIdentifier("versions.export.\(version.id)")
                            Button("恢复") { restoreTarget = version }
                            .accessibilityIdentifier("versions.restore.\(version.id)")
                            Button("删除", role: .destructive) { deleteTarget = version }
                            .accessibilityIdentifier("versions.delete.\(version.id)")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func load() async {
        state = .busy
        error = nil
        do {
            async let r = ResumeService.detail(id: resumeId)
            async let v = VersionService.list(resumeId: resumeId)
            resume = try await r
            versions = try await v
        } catch {
            self.error = errorMessage(error)
        }
        state = .done
    }

    private func loadVersion(_ summary: VersionSummary) async {
        do { viewingVersion = try await VersionService.detail(resumeId: resumeId, versionId: summary.id) }
        catch { self.error = errorMessage(error) }
    }

    private func restore(_ version: VersionSummary) async {
        do {
            try await VersionService.restore(resumeId: resumeId, versionId: version.id)
            restoreTarget = nil
            showToast("已恢复到该版本")
            await load()
        } catch { self.error = errorMessage(error) }
    }

    private func delete(_ version: VersionSummary) async {
        do {
            try await VersionService.delete(resumeId: resumeId, versionId: version.id)
            versions.removeAll { $0.id == version.id }
            deleteTarget = nil
        } catch { self.error = errorMessage(error) }
    }

    private func exportVersion(_ version: VersionSummary) async {
        do {
            let detail = try await VersionService.detail(resumeId: resumeId, versionId: version.id)
            var photo: Data?
            if let base64 = detail.photo?.data { photo = Data(base64Encoded: base64) }
            let bytes = LocalDocxExporter.export(
                data: detail.snapshot, photoJPEG: photo,
                fontFamily: FontBridge.detectDocxFont())
            shareURL = FileSharing.temporaryFile(
                data: bytes, suggestedName: "版本-\(title)-\(DateFormatting.fileDate()).docx")
        } catch { self.error = errorMessage(error) }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self.toastMessage = nil
        }
    }
}
