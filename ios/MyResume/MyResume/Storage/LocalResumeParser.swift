import Foundation

/// 本地简历文本解析：替代服务端的 AI 解析（本地版没有网络与大模型）。
/// 用启发式规则把纯文本简历映射到 ResumeData：
/// - 正则抽取手机号 / 邮箱 / 性别 / 年龄 / 求职意向；
/// - 识别「教育经历 / 专业技能 / 工作经历 / 实习经历 / 项目经历」等章节标题切段；
/// - 段内按行解析，去掉序号与项目符号后作为要点；
/// - 第一行非空且不像章节标题的当作姓名。
///
/// 规则解析不如 AI 智能，但完全离线、零成本、可预期；识别不到的字段留空由用户补全。
enum LocalResumeParser {
    private enum Section { case none, basic, education, skills, work, internship, projects, footer }

    static func parse(_ text: String) -> ResumeData {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        var data = ResumeData.empty()

        // ---- 全文抽取联系方式 ----
        let joined = text
        data.basic.phone = firstMatch(#"(?<!\d)1[3-9]\d{9}(?!\d)"#, in: joined) ?? ""
        data.basic.email = firstMatch(#"[\w.+-]+@[\w-]+\.[\w.-]+"#, in: joined) ?? ""
        data.basic.age = firstMatch(#"(\d{2})\s*岁"#, in: joined) ?? ""
        if let gender = firstMatch(#"[男女]"#, in: joined) { data.basic.gender = gender }

        // ---- 按章节切段 ----
        var section: Section = .none
        var pendingEducation: [String] = []
        var pendingSkill: [String] = []
        var pendingWork: [String] = []
        var pendingIntern: [String] = []
        var pendingProject: [String] = []
        var footerLines: [String] = []
        var nameLineDone = false

        func flushAll() {
            flushEducation(&pendingEducation, into: &data)
            flushSkills(&pendingSkill, into: &data)
            flushExperiences(&pendingWork, into: &data.work)
            flushExperiences(&pendingIntern, into: &data.internship)
            flushProjects(&pendingProject, into: &data)
        }

        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            if let matched = sectionHeader(line) {
                flushAll()
                section = matched
                continue
            }

            switch section {
            case .none, .basic:
                if !nameLineDone && looksLikeName(line) {
                    data.basic.name = line
                    nameLineDone = true
                } else if data.basic.intention.isEmpty && isIntention(line) {
                    data.basic.intention = line
                } else {
                    // 开头散落的联系方式行
                    if data.basic.phone.isEmpty { data.basic.phone = firstMatch(#"1[3-9]\d{9}"#, in: line) ?? "" }
                    if data.basic.email.isEmpty { data.basic.email = firstMatch(#"[\w.+-]+@[\w-]+\.[\w.-]+"#, in: line) ?? "" }
                }
            case .education:
                pendingEducation.append(line)
            case .skills:
                pendingSkill.append(cleanBullet(line))
            case .work:
                pendingWork.append(line)
            case .internship:
                pendingIntern.append(line)
            case .projects:
                pendingProject.append(line)
            case .footer:
                footerLines.append(line)
            }
        }
        flushAll()
        data.footer = footerLines.joined(separator: " ")

        // 若完全没识别出姓名，取第一行当姓名（尽力而为）
        if data.basic.name.isEmpty, let first = lines.first(where: { !$0.isEmpty }) {
            data.basic.name = String(first.prefix(20))
        }
        return data
    }

    // MARK: - 章节识别

    private static func sectionHeader(_ line: String) -> Section? {
        let compact = line.replacingOccurrences(of: " ", with: "")
        if compact.contains("教育经历") || compact.contains("教育背景") { return .education }
        if compact.contains("专业技能") || compact.contains("技能") || compact.contains("能力") { return .skills }
        if compact.contains("实习经历") || compact.contains("实习经验") { return .internship }
        if compact.contains("工作经历") || compact.contains("工作经验") || compact.contains("项目经验") { return .work }
        if compact.contains("项目经历") || compact.contains("项目经验") { return .projects }
        if compact.contains("求职意向") || compact.contains("个人信息") || compact.contains("基本信息") { return .basic }
        if compact.contains("自我评价") || compact.contains("声明") { return .footer }
        return nil
    }

    // MARK: - 字段判断

    private static func looksLikeName(_ line: String) -> Bool {
        let count = line.count
        return count >= 2 && count <= 10 && !line.contains("@") && !line.contains("：")
            && line.range(of: #"\d"#, options: .regularExpression) == nil
    }

    private static func isIntention(_ line: String) -> Bool {
        let compact = line.replacingOccurrences(of: " ", with: "")
        return compact.contains("工程师") || compact.contains("开发") || compact.contains("岗位")
            || compact.contains("求职") || compact.contains("经理") || compact.contains("设计师")
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        return String(text[swiftRange])
    }

    private static func cleanBullet(_ line: String) -> String {
        var s = line
        // 去序号：1. / 1、/ ① / - / · / •
        if let regex = try? NSRegularExpression(pattern: #"^\s*(?:\d+[.、)]|[①②③④⑤⑥⑦⑧⑨⑩]|[·•▪\-—])\s*"#) {
            let range = NSRange(s.startIndex..., in: s)
            s = regex.stringByReplacingMatches(in: s, range: range, withTemplate: "")
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 分段 flush

    private static func flushEducation(_ lines: inout [String], into data: inout ResumeData) {
        for line in lines {
            var item = EducationItem()
            let period = firstMatch(#"\d{4}[.\-/年]\d{1,2}|\d{4}\s*[-–—~至]\s*(\d{4}|至今)"#, in: line)
            item.period = period ?? ""
            // 用空格/制表符切块：学校、学历、专业
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "，" }).map(String.init)
            var rest: [String] = []
            for part in parts where !part.isEmpty {
                if part == item.period { continue }
                if ["本科", "硕士", "博士", "大专", "高中", "专科"].contains(part) {
                    item.degree = part
                } else {
                    rest.append(part)
                }
            }
            if !rest.isEmpty { item.school = rest[0] }
            if rest.count > 1 { item.major = rest.dropFirst().joined(separator: " ") }
            data.education.append(item)
        }
        lines.removeAll()
    }

    private static func flushSkills(_ lines: inout [String], into data: inout ResumeData) {
        for line in lines {
            // 一行一条；若是一整段，按句末标点再拆
            let pieces = line.components(separatedBy: CharacterSet(charactersIn: "。；;"))
            for piece in pieces {
                let s = cleanBullet(piece)
                if !s.isEmpty {
                    var skill = SkillItem(); skill.text = s
                    data.skills.append(skill)
                }
            }
        }
        lines.removeAll()
    }

    private static func flushExperiences(_ lines: inout [String], into array: inout [ExperienceItem]) {
        guard !lines.isEmpty else { return }
        var current: ExperienceItem?
        for line in lines {
            let cleaned = cleanBullet(line)
            let isBullet = cleaned != line.trimmingCharacters(in: .whitespaces)
            if !isBullet {
                // 非列表行：可能是新条目的标题行（含公司名/时间）
                if let existing = current, let period = firstMatch(#"\d{4}[.\-/年]"#, in: line),
                   period != existing.period {
                    array.append(existing)
                    current = nil
                }
                if current == nil {
                    var item = ExperienceItem()
                    item.period = firstMatch(#"\d{4}[.\-/年].{0,24}"#, in: line) ?? ""
                    let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
                    item.company = parts.first ?? ""
                    if parts.count > 1 { item.role = parts[1] }
                    current = item
                } else if current?.summary == nil || current?.summary?.isEmpty == true {
                    current?.summary = cleaned
                }
            } else {
                if current == nil { var item = ExperienceItem(); current = item }
                current?.points.append(cleaned)
            }
        }
        if let last = current { array.append(last) }
        lines.removeAll()
    }

    private static func flushProjects(_ lines: inout [String], into data: inout ResumeData) {
        guard !lines.isEmpty else { return }
        var current: ProjectItem?
        for line in lines {
            let cleaned = cleanBullet(line)
            let isBullet = cleaned != line.trimmingCharacters(in: .whitespaces)
            if !isBullet {
                if let existing = current {
                    data.projects.append(existing)
                    current = nil
                }
                var item = ProjectItem()
                item.period = firstMatch(#"\d{4}[.\-/年].{0,24}"#, in: line) ?? ""
                let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
                item.name = parts.first ?? ""
                if parts.count > 1 { item.description = parts[1] }
                current = item
            } else {
                if current == nil { var item = ProjectItem(); current = item }
                current?.points.append(cleaned)
            }
        }
        if let last = current { data.projects.append(last) }
        lines.removeAll()
    }
}
