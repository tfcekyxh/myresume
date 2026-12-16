import SwiftUI

/// 编辑页，对应 Web 的 EditPage + ResumeForm。
/// 工具栏：导入简历 / 存档 / 导出 Word / 导出 PDF；下方是 7 个固定模块表单。
struct EditResumeView: View {
    @EnvironmentObject var appState: AppState
    @Binding var path: NavigationPath
    let resumeId: String
    let title: String

    @StateObject private var draft: DraftViewModel
    @State private var showImport = false
    @State private var showArchive = false
    @State private var shareURL: URL?
    @State private var actionError: String?
    @State private var busyAction: String?
    @Environment(\.scenePhase) private var scenePhase

    init(resumeId: String, title: String, path: Binding<NavigationPath>) {
        self.resumeId = resumeId
        self.title = title
        self._path = path
        _draft = StateObject(wrappedValue: DraftViewModel(resumeId: resumeId))
    }

    var body: some View {
        Group {
            if draft.state == .idle || draft.state == .busy {
                LoadingView()
            } else {
                formContent
            }
        }
        .task { await draft.load() }
        .onChange(of: scenePhase) { newPhase in
            // 进入后台立即补发，等价 Web 的 visibilitychange/pagehide keepalive
            if newPhase == .background || newPhase == .inactive {
                Task { await draft.flush() }
            }
        }
        .sheet(isPresented: $showImport) {
            ImportResumeView { imported in
                draft.applyImport(imported)
            }
        }
        .sheet(isPresented: $showArchive) {
            ArchiveDialog(resumeId: resumeId, draft: draft)
        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil },
            set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
    }

    private var formContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = draft.error {
                    ErrorBanner(message: error)
                }
                if let actionError {
                    ErrorBanner(message: actionError)
                }

                // 保存状态 + 操作按钮（对应 Web 的工具栏）
                HStack {
                    Text(draft.saveStatus.text)
                        .font(.caption)
                        .accessibilityIdentifier("edit.saveStatus")
                        .foregroundStyle(draft.saveStatus == .error ? .red : .secondary)
                    Spacer()
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                    toolbarButton("导入简历", systemImage: "square.and.arrow.down") {
                        showImport = true
                    }
                    toolbarButton("存档", systemImage: "archivebox") {
                        showArchive = true
                    }
                    exportButton(format: "docx", label: "导出 Word")
                    exportButton(format: "pdf", label: "导出 PDF")
                }

                Divider()

                ResumeFormView(draft: draft)
            }
            .padding()
        }
    }

    private func toolbarButton(_ label: String, systemImage: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: systemImage).font(.subheadline)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .accessibilityIdentifier("edit.toolbar.\(label)")
    }

    private func exportButton(format: String, label: String) -> some View {
        Button {
            Task { await export(format: format) }
        } label: {
            HStack(spacing: 4) {
                if busyAction == format { ProgressView().controlSize(.small) }
                Label(label, systemImage: "square.and.arrow.up").font(.subheadline)
            }
        }
        .buttonStyle(.bordered)
        .disabled(busyAction != nil)
        .accessibilityIdentifier("edit.export.\(format)")
    }

    private func export(format: String) async {
        busyAction = format
        actionError = nil
        await draft.flush()
        do {
            let (data, filename) = try await ExportService.export(
                resumeId: resumeId, format: format, fontFamily: FontBridge.detectDocxFont())
            shareURL = FileSharing.temporaryFile(data: data, suggestedName: filename)
        } catch {
            actionError = errorMessage(error)
        }
        busyAction = nil
    }
}

/// 存档弹窗，对应 Web 的 SaveVersionButton 对话框。
struct ArchiveDialog: View {
    @Environment(\.dismiss) private var dismiss
    let resumeId: String
    @ObservedObject var draft: DraftViewModel
    @State private var note = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("如：投递前端岗的版本", text: $note, axis: .vertical)
                } header: {
                    Text("备注（可选）")
                } footer: {
                    Text("把当前草稿存成一个只读版本，之后可在「版本记录」里查看或恢复。")
                }
                if let error { Section { ErrorBanner(message: error) } }
            }
            .navigationTitle("存档当前内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认存档") {
                        Task {
                            busy = true
                            await draft.flush()
                            do {
                                _ = try await VersionService.create(resumeId: resumeId, note: note)
                                dismiss()
                            } catch {
                                self.error = errorMessage(error)
                            }
                            busy = false
                        }
                    }
                    .disabled(busy)
                }
            }
        }
    }
}
