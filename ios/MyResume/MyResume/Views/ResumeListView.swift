import SwiftUI

/// 简历列表页，对应 Web 的 ResumeListPage。
/// 新建 / 重命名 / 删除 / 登出 / 管理员入口；登录后默认跳回最近编辑的那份。
struct ResumeListView: View {
    @Binding var path: NavigationPath
    /// 只在 App 首次冷启动时自动进入最近编辑的简历；备份页 dismiss 回来时不要再跳。
    @Binding var didInitialJump: Bool

    @State private var resumes: [ResumeListItem] = []
    @State private var state: AsyncState = .idle
    @State private var error: String?
    @State private var showCreate = false
    @State private var editingResume: ResumeListItem?
    @State private var deleteTarget: ResumeListItem?

    var body: some View {
        List {
            if let error {
                Section { ErrorBanner(message: error) }
            }

            if state == .idle && resumes.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(.secondary)
                        Text("还没有简历，先建一份吧。").foregroundStyle(.secondary)
                        Button("新建简历") { showCreate = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            }

            Section {
                ForEach(resumes) { resume in
                    HStack {
                        Button {
                            path.append(Route.edit(id: resume.id, title: resume.title))
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "doc.text").foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(resume.title).font(.body)
                                    Text("最后修改于 \(DateFormatting.display(resume.updatedAt))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("resume.row.\(resume.id)")

                        Spacer()

                        Menu {
                            Button("重命名") { editingResume = resume }
                            Button("版本记录") {
                                path.append(Route.versions(id: resume.id, title: resume.title))
                            }
                            Button("删除", role: .destructive) { deleteTarget = resume }
                        .accessibilityIdentifier("resume.menu.delete")
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("resume.menu.\(resume.id)")
                    }
                }
            } footer: {
                if !resumes.isEmpty {
                    Text("一个人可以有多份简历，比如前端、后端、全栈各一份。")
                }
            }
        }
        .overlay {
            if state == .busy { ProgressView() }
        }
        .navigationTitle("我的简历")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showCreate = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier("resume.create")
            }
        }
        .refreshable { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .resumeDataDidChange)) { _ in
            // 导入备份 / 清空数据后整库变了，必须刷新列表（.task 不会因页内 present 而重跑）
            Task { await load() }
        }
        .task {
            await load()
            // 关键：只跳一次。sheet 关闭/备份页返回都会让 .task 重跑，
            // 若不加这个守卫，点「数据备份」会被跳转覆盖成简历编辑页。
            guard !didInitialJump else { return }
            didInitialJump = true
            await jumpToLastResume()
        }
        .sheet(isPresented: $showCreate) {
            TitleDialog(title: "新建简历", description: "给它起个名字，比如「前端工程师简历」。", initialValue: "") { value in
                let created = try await ResumeService.create(title: value)
                await MainActor.run {
                    resumes.insert(created, at: 0)
                    path.append(Route.edit(id: created.id, title: created.title))
                }
            }
        }
        .sheet(item: $editingResume) { resume in
            TitleDialog(title: "重命名简历", description: "只改名称，内容与版本记录不受影响。", initialValue: resume.title) { value in
                let updated = try await ResumeService.rename(id: resume.id, title: value)
                await MainActor.run {
                    if let idx = resumes.firstIndex(where: { $0.id == updated.id }) {
                        resumes[idx] = updated
                    }
                }
            }
        }
        .alert("删除简历？", isPresented: Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) {}
            Button("确认删除", role: .destructive) {
                if let target = deleteTarget {
                    Task { await remove(target) }
                }
            }
        } message: {
            Text("“\(deleteTarget?.title ?? "")”的内容、证件照与全部版本记录都会被删除，此操作不可撤销。")
        }
    }

    private func load() async {
        state = .busy
        error = nil
        do {
            let list = try await ResumeService.list()
            resumes = list
        } catch {
            self.error = errorMessage(error)
        }
        state = .done
    }

    /// 对应 Web 的 lastResumeEditTarget：有最近编辑记录则直接进那份。
    private func jumpToLastResume() async {
        guard let lastId = AppConfig.lastResumeId(for: "local"),
              let target = resumes.first(where: { $0.id == lastId }) else { return }
        path.append(Route.edit(id: target.id, title: target.title))
    }

    private func remove(_ resume: ResumeListItem) async {
        do {
            try await ResumeService.delete(id: resume.id)
            AppConfig.forgetLastResume("local", resumeId: resume.id)
            resumes.removeAll { $0.id == resume.id }
        } catch {
            self.error = errorMessage(error)
        }
    }
}

/// 新建 / 重命名共用的标题输入弹窗，对应 Web 的 TitleDialog。
struct TitleDialog: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let description: String
    let initialValue: String
    let onSubmit: (String) async throws -> Void

    @State private var value: String
    @State private var state: AsyncState = .idle
    @State private var error: String?

    init(title: String, description: String, initialValue: String,
         onSubmit: @escaping (String) async throws -> Void) {
        self.title = title
        self.description = description
        self.initialValue = initialValue
        self.onSubmit = onSubmit
        _value = State(initialValue: initialValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("如：前端工程师简历", text: $value)
                        .accessibilityIdentifier("dialog.title")
                } header: {
                    Text("简历名称")
                } footer: {
                    Text(description)
                }
                if let error {
                    Section { ErrorBanner(message: error) }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        Task {
                            state = .busy
                            do {
                                try await onSubmit(value.trimmingCharacters(in: .whitespacesAndNewlines))
                                dismiss()
                            } catch {
                                self.error = errorMessage(error)
                            }
                            state = .idle
                        }
                    }
                    .disabled(state == .busy || value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("dialog.confirm")
                }
            }
        }
    }
}
