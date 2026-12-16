import SwiftUI

/// 7 个固定模块的表单，顺序与 shared/RESUME_MODULES 完全一致：
/// 基本信息 → 教育 → 专业技能 → 工作 → 实习 → 项目 → 页脚。
/// 每个字段改动后调用 draft.scheduleSave() 触发 1s 防抖保存。
///
/// 多条目模块用 ForEach($binding) 拿到每个条目的双向绑定；删除时用条目的 id
/// 从数组里移除（捕获 id 值而非 binding，避免删除后索引失效）。
struct ResumeFormView: View {
    @ObservedObject var draft: DraftViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            basicSection
            educationSection
            skillsSection
            workSection
            internshipSection
            projectsSection
            footerSection
        }
    }

    private func changed() { draft.scheduleSave() }

    // MARK: - 基本信息
    private var basicSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "基本信息")
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    Field("姓名") {
                        TextField("", text: binding($draft.data.basic.name))
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("form.basic.name")
                    }
                    Field("求职意向") {
                        TextField("", text: binding($draft.data.basic.intention))
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("form.basic.intention")
                    }
                    HStack(spacing: 12) {
                        Field("性别") {
                            TextField("", text: binding($draft.data.basic.gender)).textFieldStyle(.roundedBorder)
                        }
                        Field("年龄") {
                            TextField("", text: binding($draft.data.basic.age)).textFieldStyle(.roundedBorder)
                        }
                    }
                    Field("电话") {
                        TextField("", text: binding($draft.data.basic.phone))
                            .keyboardType(.phonePad).textFieldStyle(.roundedBorder)
                    }
                    Field("邮箱") {
                        TextField("", text: binding($draft.data.basic.email))
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                    }
                }
                PhotoField(draft: draft)
            }
        }
    }

    // MARK: - 教育经历（多条，可增删）
    private var educationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "教育经历")
            ForEach($draft.data.education) { $item in
                let itemId = $item.wrappedValue.id
                ItemCard {
                    Field("学校") { TextField("", text: $item.school).textFieldStyle(.roundedBorder) }
                    HStack(spacing: 12) {
                        Field("学历") { TextField("", text: $item.degree).textFieldStyle(.roundedBorder) }
                        Field("专业") { TextField("", text: $item.major).textFieldStyle(.roundedBorder) }
                    }
                    Field("时间") { TextField("", text: $item.period).textFieldStyle(.roundedBorder) }
                } onDelete: {
                    draft.data.education.removeAll { $0.id == itemId }
                    changed()
                }
            }
            AddButton(title: "添加教育经历") {
                draft.data.education.append(EducationItem())
                changed()
            }
        }
    }

    // MARK: - 专业技能（多条，单段文字带编号）
    private var skillsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "专业技能")
            ForEach($draft.data.skills) { $item in
                let itemId = $item.wrappedValue.id
                let number = (draft.data.skills.firstIndex { $0.id == itemId } ?? 0) + 1
                HStack(alignment: .top, spacing: 8) {
                    Text("\(number).").font(.body).frame(width: 24, alignment: .trailing)
                    BorderedTextEditor(placeholder: "技能描述", text: $item.text, minHeight: 44)
                    Button {
                        draft.data.skills.removeAll { $0.id == itemId }
                        changed()
                    } label: {
                        Image(systemName: "trash").foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                }
            }
            AddButton(title: "添加技能") {
                draft.data.skills.append(SkillItem())
                changed()
            }
        }
    }

    // MARK: - 工作经历
    private var workSection: some View {
        experienceSection(title: "工作经历", items: $draft.data.work)
    }

    // MARK: - 实习经历
    private var internshipSection: some View {
        experienceSection(title: "实习经历", items: $draft.data.internship)
    }

    private func experienceSection(title: String, items: Binding<[ExperienceItem]>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title)
            ForEach(items) { $item in
                let itemId = $item.wrappedValue.id
                ItemCard {
                    Field("公司") { TextField("", text: $item.company).textFieldStyle(.roundedBorder) }
                    HStack(spacing: 12) {
                        Field("职位") { TextField("", text: $item.role).textFieldStyle(.roundedBorder) }
                        Field("时间") { TextField("", text: $item.period).textFieldStyle(.roundedBorder) }
                    }
                    Field("概述（可选）") {
                        BorderedTextEditor(placeholder: "", text: binding($item.summary, default: ""), minHeight: 60)
                    }
                    PointsEditor(title: "要点列表", points: $item.points, onChanged: changed)
                } onDelete: {
                    items.wrappedValue.removeAll { $0.id == itemId }
                    changed()
                }
            }
            AddButton(title: "添加\(title)") {
                items.wrappedValue.append(ExperienceItem())
                changed()
            }
        }
    }

    // MARK: - 项目经历
    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "项目经历")
            ForEach($draft.data.projects) { $item in
                let itemId = $item.wrappedValue.id
                ItemCard {
                    HStack(spacing: 12) {
                        Field("项目名") { TextField("", text: $item.name).textFieldStyle(.roundedBorder) }
                        Field("类型") { TextField("", text: binding($item.type, default: "")).textFieldStyle(.roundedBorder) }
                    }
                    Field("时间") { TextField("", text: $item.period).textFieldStyle(.roundedBorder) }
                    Field("项目描述") {
                        BorderedTextEditor(placeholder: "", text: $item.description, minHeight: 70)
                    }
                    Field("技术栈") {
                        BorderedTextEditor(placeholder: "", text: $item.techStack, minHeight: 50)
                    }
                    PointsEditor(title: "要点列表", points: $item.points, onChanged: changed)
                } onDelete: {
                    draft.data.projects.removeAll { $0.id == itemId }
                    changed()
                }
            }
            AddButton(title: "添加项目经历") {
                draft.data.projects.append(ProjectItem())
                changed()
            }
        }
    }

    // MARK: - 页脚
    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "页脚")
            BorderedTextEditor(placeholder: "留空则不输出", text: binding($draft.data.footer), minHeight: 60)
        }
    }

    /// 普通字段的双向绑定；每次写入后触发自动保存。
    private func binding(_ value: Binding<String>) -> Binding<String> {
        Binding(
            get: { value.wrappedValue },
            set: { value.wrappedValue = $0; changed() }
        )
    }

    /// 可选字段用默认值绑定（nil 显示为 ""，非空写回）。
    private func binding(_ value: Binding<String?>, default defaultValue: String) -> Binding<String> {
        Binding(
            get: { value.wrappedValue ?? defaultValue },
            set: { value.wrappedValue = $0; changed() }
        )
    }
}

/// 单条目卡片：内容 + 删除按钮。
struct ItemCard<Content: View>: View {
    @ViewBuilder let content: Content
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Label("删除", systemImage: "trash").font(.caption)
                }
                .buttonStyle(.borderless)
            }
            content
        }
        .padding(12)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct AddButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus.circle.fill")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityIdentifier("form.add.\(title)")
    }
}
