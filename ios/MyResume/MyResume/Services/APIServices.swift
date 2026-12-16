import Foundation

// MARK: - 认证服务

/// 对应 client/src/lib/auth.ts。
enum AuthService {
    static func currentUser() async throws -> CurrentUser? {
        do {
            return try await APIClient.shared.request("/auth/me")
        } catch let error as APIError where error.isUnauthorized {
            return nil // 未登录不算错误，与 Web 的 useCurrentUser 一致
        }
    }

    static func login(username: String, password: String) async throws -> CurrentUser {
        let body = ["username": username, "password": password]
        return try await APIClient.shared.request("/auth/login", method: "POST", body: body)
    }

    static func register(username: String, password: String) async throws -> CurrentUser {
        let body = ["username": username, "password": password]
        return try await APIClient.shared.request("/auth/register", method: "POST", body: body)
    }

    static func logout() async throws {
        try await APIClient.shared.requestNoBody("/auth/logout", method: "POST")
    }
}

// MARK: - 简历服务

/// 对应 client/src/lib/resume.ts。
enum ResumeService {
    static func list() async throws -> [ResumeListItem] {
        try await APIClient.shared.request("/resumes")
    }

    static func detail(id: String) async throws -> ResumeRecord {
        try await APIClient.shared.request("/resumes/\(id)")
    }

    static func create(title: String) async throws -> ResumeListItem {
        try await APIClient.shared.request("/resumes", method: "POST", body: ["title": title])
    }

    static func rename(id: String, title: String) async throws -> ResumeListItem {
        try await APIClient.shared.request("/resumes/\(id)", method: "PATCH", body: ["title": title])
    }

    static func delete(id: String) async throws {
        try await APIClient.shared.requestNoBody("/resumes/\(id)", method: "DELETE")
    }

    /// 草稿自动保存：整体 PATCH { data }。
    static func saveDraft(id: String, data: ResumeData) async throws -> DraftSaveResponse {
        try await APIClient.shared.request("/resumes/\(id)/draft", method: "PATCH", body: ["data": data])
    }
}

// MARK: - 版本服务

/// 对应 client/src/lib/versions.ts。
enum VersionService {
    static func list(resumeId: String) async throws -> [VersionSummary] {
        try await APIClient.shared.request("/resumes/\(resumeId)/versions")
    }

    static func detail(resumeId: String, versionId: String) async throws -> VersionDetail {
        try await APIClient.shared.request("/resumes/\(resumeId)/versions/\(versionId)")
    }

    /// 存档：POST { note }。
    static func create(resumeId: String, note: String) async throws -> VersionSummary {
        try await APIClient.shared.request("/resumes/\(resumeId)/versions", method: "POST", body: ["note": note])
    }

    static func delete(resumeId: String, versionId: String) async throws {
        try await APIClient.shared.requestNoBody(
            "/resumes/\(resumeId)/versions/\(versionId)", method: "DELETE")
    }

    static func restore(resumeId: String, versionId: String) async throws {
        try await APIClient.shared.requestNoBody(
            "/resumes/\(resumeId)/versions/\(versionId)/restore", method: "POST")
    }

    /// 管理员：把版本快照做成 docx + PDF 发到配置的邮箱。
    static func emailVersion(
        resumeId: String,
        versionId: String,
        fontFamily: String
    ) async throws -> EmailVersionResponse {
        try await APIClient.shared.request(
            "/admin/resumes/\(resumeId)/versions/\(versionId)/email",
            method: "POST",
            body: ["fontFamily": fontFamily]
        )
    }
}

// MARK: - 照片服务

/// 对应 client/src/lib/photo.ts。
enum PhotoService {
    static func get(resumeId: String) async throws -> PhotoRecord {
        try await APIClient.shared.request("/resumes/\(resumeId)/photo")
    }

    /// base64（无 data URL 前缀）直接上传。
    static func upload(resumeId: String, base64: String) async throws -> IdResponse {
        try await APIClient.shared.request(
            "/resumes/\(resumeId)/photo", method: "POST", body: ["data": base64])
    }
}

// MARK: - 导入解析服务

/// 对应 client/src/lib/import.ts。结构化解析在服务端调大模型，App 只传文本。
enum ImportService {
    static func parse(text: String) async throws -> ResumeData {
        let response: ImportParseResponse = try await APIClient.shared.request(
            "/import/parse", method: "POST", body: ["text": text])
        return response.data
    }
}

// MARK: - 导出服务

/// 对应 client/src/components/export-button.tsx。
enum ExportService {
    /// 返回文件字节与服务端建议的文件名；fontFamily 仅 docx 需要。
    static func export(resumeId: String, format: String, fontFamily: String? = nil) async throws -> (Data, String?) {
        var body: [String: String]? = nil
        if format == "docx" {
            body = ["fontFamily": fontFamily ?? FontDetector.fallbackFamily]
        }
        return try await APIClient.shared.download(
            "/resumes/\(resumeId)/export/\(format)", method: "POST", body: body)
    }
}

// MARK: - 管理员备份服务

/// 对应 client/src/lib/backup.ts。
enum BackupService {
    static func download() async throws -> (Data, String?) {
        try await APIClient.shared.download("/admin/backup", method: "GET")
    }

    static func validate(fileData: Data) async throws -> SnapshotSummary {
        try await APIClient.shared.uploadBinary("/admin/backup/validate", data: fileData)
    }

    static func `import`(fileData: Data) async throws -> SnapshotSummary {
        try await APIClient.shared.uploadBinary("/admin/backup/import", data: fileData)
    }
}
