import SwiftUI

/// 简历只读预览，对应 Web 的 ResumeReadonly。
/// 按固定模块顺序渲染，章节标题沿用白字黑底；供版本查看与草稿查看共用。
struct ResumeReadonlyView: View {
    @Environment(\.dismiss) private var dismiss
    let data: ResumeData
    let photoBase64: String?
    let title: String

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 头部：文字 + 证件照
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(data.basic.name).font(.title2.bold())
                            Text(data.basic.intention).font(.subheadline).foregroundStyle(.secondary)
                            if !data.basic.phone.isEmpty { Text("电话：\(data.basic.phone)").font(.caption) }
                            if !data.basic.email.isEmpty { Text("邮箱：\(data.basic.email)").font(.caption) }
                            if !data.basic.gender.isEmpty || !data.basic.age.isEmpty {
                                Text("\(data.basic.gender) \(data.basic.age)").font(.caption)
                            }
                        }
                        Spacer()
                        if let base64 = photoBase64, let imgData = Data(base64Encoded: base64),
                           let image = UIImage(data: imgData) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 76, height: 84).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                    }

                    if !data.education.isEmpty {
                        block("教育经历") {
                            ForEach(data.education) { item in
                                row(title: item.school, subtitle: [item.degree, item.major, item.period]
                                    .filter { !$0.isEmpty }.joined(separator: " · "))
                            }
                        }
                    }

                    if !data.skills.isEmpty {
                        block("专业技能") {
                            ForEach(Array(data.skills.enumerated()), id: \.element.id) { i, item in
                                Text("\(i + 1). \(item.text)").font(.body)
                            }
                        }
                    }

                    if !data.work.isEmpty {
                        block("工作经历") { experienceRows(data.work) }
                    }
                    if !data.internship.isEmpty {
                        block("实习经历") { experienceRows(data.internship) }
                    }
                    if !data.projects.isEmpty {
                        block("项目经历") {
                            ForEach(data.projects) { item in
                                VStack(alignment: .leading, spacing: 2) {
                                    row(title: item.name, subtitle: [item.type, item.period]
                                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    if !item.description.isEmpty { Text(item.description).font(.caption) }
                                    if !item.techStack.isEmpty { Text("技术栈：\(item.techStack)").font(.caption) }
                                    numbered(item.points)
                                }
                            }
                        }
                    }

                    if !data.footer.isEmpty {
                        Text(data.footer).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func experienceRows(_ items: [ExperienceItem]) -> some View {
        ForEach(items) { item in
            VStack(alignment: .leading, spacing: 2) {
                row(title: [item.company, item.role].filter { !$0.isEmpty }.joined(separator: " · "), subtitle: item.period)
                if let summary = item.summary, !summary.isEmpty {
                    Text(summary).font(.caption)
                }
                numbered(item.points)
            }
        }
    }

    private func numbered(_ points: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(points.enumerated()), id: \.offset) { i, p in
                Text("\(i + 1). \(p)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(title: String, subtitle: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.body)
            Spacer()
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: title)
            content()
        }
    }
}
