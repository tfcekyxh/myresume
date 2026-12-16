import SwiftUI
import UniformTypeIdentifiers

/// 导入简历页，对应 Web 的 ImportResumeButton 对话框。
/// 两阶段：输入（粘贴文本 / 选文件提取）→ 解析 → 摘要预览 → 确认整体覆盖。
struct ImportResumeView: View {
    @Environment(\.dismiss) private var dismiss
    let onImport: (ResumeData) -> Void

    @State private var phase: Phase = .input
    @State private var text = ""
    @State private var fileName: String?
    @State private var extracting = false
    @State private var parsing = false
    @State private var error: String?
    @State private var parsed: ResumeData?
    @State private var showFilePicker = false
    @State private var warningShown = false

    private let minLength = 20
    private let maxLength = 50_000

    var body: some View {
        NavigationStack {
            Group {
                if phase == .input {
                    inputView
                } else if let parsed {
                    previewView(parsed)
                }
            }
            .navigationTitle("导入简历")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .sheet(isPresented: $showFilePicker) {
                DocumentPicker(types: fileTypes) { url in
                    Task { await extractFile(url) }
                }
            }
            .alert("导入提示", isPresented: $warningShown) {
                Button("我知道了") {}
            } message: {
                Text("简历文本会发送给解析服务，不会被保存。AI 解析可能存在误差，导入后请逐条核对；证件照不会被改动。")
            }
            .onAppear { warningShown = true }
        }
    }

    private var fileTypes: [UTType] {
        [.plainText, .text, UTType(filenameExtension: "md")!,
         UTType(filenameExtension: "docx")!, .pdf]
    }

    private var inputView: some View {
        Form {
            Section {
                BorderedTextEditor(placeholder: "把简历内容粘贴到这里，或从下方选择文件自动提取", text: $text, minHeight: 180)
                HStack {
                    Text("\(text.trimmingCharacters(in: .whitespacesAndNewlines).count)/\(maxLength) 字")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).count < minLength && !text.isEmpty {
                        Text("至少输入 \(minLength) 个字").font(.caption).foregroundStyle(.orange)
                    }
                }
            } header: {
                Text("简历文本")
            }

            Section {
                Button {
                    showFilePicker = true
                } label: {
                    HStack {
                        Label("选择文件（.txt / .md / .docx / .pdf）", systemImage: "folder")
                        Spacer()
                        if extracting { ProgressView() }
                    }
                }
                .disabled(extracting)
                if let fileName {
                    Text("已提取「\(fileName)」的文字，可在上方检查或修改")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("或选择文件")
            }

            if let error { Section { ErrorBanner(message: error) } }

            Section {
                Button {
                    Task { await parse() }
                } label: {
                    HStack {
                        Spacer()
                        if parsing { ProgressView().tint(.white) }
                        Text(parsing ? "解析中，预计 10~60 秒…" : "开始解析")
                        Spacer()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canParse)
            }
        }
    }

    private func previewView(_ data: ResumeData) -> some View {
        Form {
            Section {
                summaryRow("姓名", data.basic.name.isEmpty ? "（未识别）" : data.basic.name)
                summaryRow("求职意向", data.basic.intention.isEmpty ? "（未识别）" : data.basic.intention)
                summaryRow("教育经历", "\(data.education.count) 条")
                summaryRow("专业技能", "\(data.skills.count) 条")
                summaryRow("工作经历", "\(data.work.count) 条")
                summaryRow("实习经历", "\(data.internship.count) 条")
                summaryRow("项目经历", "\(data.projects.count) 条")
            } header: {
                Text("解析结果摘要")
            } footer: {
                Text("确认后将整体覆盖当前表单的全部内容，并随草稿自动保存。")
            }

            Section {
                Button("确认覆盖") {
                    onImport(data)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                Button("返回修改") { phase = .input; parsed = nil }
            }
        }
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).frame(width: 76, alignment: .leading)
            Text(value)
        }
    }

    private var canParse: Bool {
        let len = text.trimmingCharacters(in: .whitespacesAndNewlines).count
        return len >= minLength && len <= maxLength && !extracting && !parsing
    }

    private func extractFile(_ url: URL) async {
        extracting = true
        error = nil
        do {
            text = try await ResumeFileExtractor.extract(from: url)
            fileName = url.lastPathComponent
        } catch {
            self.error = errorMessage(error)
            fileName = nil
        }
        extracting = false
    }

    private func parse() async {
        parsing = true
        error = nil
        do {
            parsed = try await ImportService.parse(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
            phase = .preview
        } catch {
            self.error = errorMessage(error)
        }
        parsing = false
    }

    enum Phase { case input, preview }
}
