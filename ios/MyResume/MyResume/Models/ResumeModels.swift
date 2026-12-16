import Foundation

// MARK: - 简历内容模型

/// 对应 shared/src/resume-schema.ts 的 ResumeData。
/// 字段、可选性、顺序与 Web / 后端完全一致，保证同一份 JSON 双向可解析。
struct ResumeData: Codable, Equatable {
    var basic: BasicInfo
    var education: [EducationItem]
    var skills: [SkillItem]
    var work: [ExperienceItem]
    var internship: [ExperienceItem]
    var projects: [ProjectItem]
    var footer: String

    /// 与服务端 createEmptyResumeData() 一致的空草稿。
    static func empty() -> ResumeData {
        ResumeData(
            basic: BasicInfo(),
            education: [],
            skills: [],
            work: [],
            internship: [],
            projects: [],
            footer: ""
        )
    }
}

struct BasicInfo: Codable, Equatable {
    var name: String = ""
    var intention: String = ""
    var gender: String = ""
    var age: String = ""
    var phone: String = ""
    var email: String = ""
}

struct EducationItem: Codable, Identifiable {
    var id = UUID()
    var school: String = ""
    var degree: String = ""
    var major: String = ""
    var period: String = ""

    enum CodingKeys: String, CodingKey {
        case school, degree, major, period
    }
}

// 列表条目用随机 UUID 做 SwiftUI 身份，但内容相等性只比业务字段：
// 否则每次 decode 生成的新 id 会让「内容相同」被判为不等，草稿脏检查会误报。
extension EducationItem: Equatable {
    static func == (l: EducationItem, r: EducationItem) -> Bool {
        l.school == r.school && l.degree == r.degree && l.major == r.major && l.period == r.period
    }
}

struct SkillItem: Codable, Identifiable {
    var id = UUID()
    var text: String = ""

    enum CodingKeys: String, CodingKey {
        case text
    }
}

extension SkillItem: Equatable {
    static func == (l: SkillItem, r: SkillItem) -> Bool { l.text == r.text }
}

/// 工作经历与实习经历共用。summary 可选，对应 schema 的 .optional()。
struct ExperienceItem: Codable, Identifiable {
    var id = UUID()
    var company: String = ""
    var role: String = ""
    var period: String = ""
    var summary: String?
    var points: [String] = []

    enum CodingKeys: String, CodingKey {
        case company, role, period, summary, points
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        company = try c.decodeIfPresent(String.self, forKey: .company) ?? ""
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? ""
        period = try c.decodeIfPresent(String.self, forKey: .period) ?? ""
        // 兼容「字段缺失」与「显式 null」两种情况
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        points = try c.decodeIfPresent([String].self, forKey: .points) ?? []
    }
}

extension ExperienceItem: Equatable {
    static func == (l: ExperienceItem, r: ExperienceItem) -> Bool {
        l.company == r.company && l.role == r.role && l.period == r.period
            && l.summary == r.summary && l.points == r.points
    }
}

struct ProjectItem: Codable, Identifiable {
    var id = UUID()
    var name: String = ""
    /// 可选：兼容加字段之前存下的草稿
    var type: String?
    var period: String = ""
    var description: String = ""
    var techStack: String = ""
    var points: [String] = []

    enum CodingKeys: String, CodingKey {
        case name, type, period, description, techStack, points
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        type = try c.decodeIfPresent(String.self, forKey: .type)
        period = try c.decodeIfPresent(String.self, forKey: .period) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        techStack = try c.decodeIfPresent(String.self, forKey: .techStack) ?? ""
        points = try c.decodeIfPresent([String].self, forKey: .points) ?? []
    }
}

extension ProjectItem: Equatable {
    static func == (l: ProjectItem, r: ProjectItem) -> Bool {
        l.name == r.name && l.type == r.type && l.period == r.period
            && l.description == r.description && l.techStack == r.techStack && l.points == r.points
    }
}

// MARK: - 模块元信息（顺序固定，与 RESUME_MODULES 一致）

enum ResumeModuleKey: String, CaseIterable {
    case basic, education, skills, work, internship, projects, footer

    var title: String {
        switch self {
        case .basic: return "基本信息"
        case .education: return "教育经历"
        case .skills: return "专业技能"
        case .work: return "工作经历"
        case .internship: return "实习经历"
        case .projects: return "项目经历"
        case .footer: return "页脚"
        }
    }

    /// 是否可增删多条
    var multiple: Bool {
        switch self {
        case .basic, .footer: return false
        default: return true
        }
    }
}

// MARK: - 字段长度上限（与 zod schema 对齐，输入即存不做格式校验）

enum FieldLimit {
    static let name = 50
    static let short = 100
    static let mid = 300
    static let long = 1000
    static let skill = 500
    static let period = 50
    static let genderAge = 10
    static let phone = 30
    static let email = 100
}
