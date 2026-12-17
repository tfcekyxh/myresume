import Foundation

/// 本地版服务层：所有方法签名与原来的网络版保持一致，视图层无需改动。
/// 内部一律走 LocalDatabase / Local*Exporter，不发起任何网络请求。
/// 枚举名保留（ResumeService / VersionService 等）是为了最小化视图改动。

// MARK: - 认证（本地版为单用户，固定身份）

enum AuthService {
    /// 本地版始终有一个"用户"，仅供 UI 显示，不涉及登录。
    static func currentUser() -> CurrentUser? {
        CurrentUser(id: "local", username: "本地", isAdmin: true)
    }

    static func login(username: String, password: String) async throws -> CurrentUser {
        currentUser()!
    }

    static func register(username: String, password: String) async throws -> CurrentUser {
        currentUser()!
    }

    static func logout() async throws {}
}

// MARK: - 简历服务

enum ResumeService {
    static func list() async throws -> [ResumeListItem] {
        LocalDatabase.shared.listResumes()
    }

    static func detail(id: String) async throws -> ResumeRecord {
        guard let record = LocalDatabase.shared.detail(id: id) else {
            throw LocalError.notFound("简历不存在或已删除")
        }
        return record
    }

    static func create(title: String) async throws -> ResumeListItem {
        LocalDatabase.shared.createResume(title: title)
    }

    static func rename(id: String, title: String) async throws -> ResumeListItem {
        guard let item = LocalDatabase.shared.renameResume(id: id, title: title) else {
            throw LocalError.notFound("简历不存在或已删除")
        }
        return item
    }

    static func delete(id: String) async throws {
        LocalDatabase.shared.deleteResume(id: id)
    }

    /// 草稿自动保存：整体覆盖 data。
    static func saveDraft(id: String, data: ResumeData) async throws -> DraftSaveResponse {
        guard let result = LocalDatabase.shared.saveDraft(id: id, data: data) else {
            throw LocalError.notFound("简历不存在或已删除")
        }
        return result
    }
}

// MARK: - 版本服务

enum VersionService {
    static func list(resumeId: String) async throws -> [VersionSummary] {
        LocalDatabase.shared.listVersions(resumeId: resumeId)
    }

    static func detail(resumeId: String, versionId: String) async throws -> VersionDetail {
        guard let detail = LocalDatabase.shared.versionDetail(resumeId: resumeId, versionId: versionId) else {
            throw LocalError.notFound("版本不存在或已删除")
        }
        return detail
    }

    /// 存档：把当前草稿与照片存成只读快照。
    static func create(resumeId: String, note: String) async throws -> VersionSummary {
        let db = LocalDatabase.shared
        guard let record = db.detail(id: resumeId) else {
            throw LocalError.notFound("简历不存在或已删除")
        }
        let photo = db.getPhoto(resumeId: resumeId)?.data
        guard let version = db.createVersion(resumeId: resumeId, note: note,
                                             data: record.data, photoBase64: photo) else {
            throw LocalError.saveFailed("存档失败")
        }
        return version
    }

    static func delete(resumeId: String, versionId: String) async throws {
        LocalDatabase.shared.deleteVersion(resumeId: resumeId, versionId: versionId)
    }

    static func restore(resumeId: String, versionId: String) async throws {
        LocalDatabase.shared.restoreVersion(resumeId: resumeId, versionId: versionId)
    }

    /// 本地版无邮件能力：导出快照文件由用户自行发送。
    static func emailVersion(resumeId: String, versionId: String,
                             fontFamily: String) async throws -> EmailVersionResponse {
        throw LocalError.unsupported("本地版不支持邮件发送，请用「导出」后自行发送文件")
    }
}

// MARK: - 照片服务

enum PhotoService {
    static func get(resumeId: String) async throws -> PhotoRecord {
        guard let photo = LocalDatabase.shared.getPhoto(resumeId: resumeId) else {
            throw LocalError.notFound("还没有证件照")
        }
        return photo
    }

    static func upload(resumeId: String, base64: String) async throws -> IdResponse {
        guard let result = LocalDatabase.shared.setPhoto(resumeId: resumeId, base64: base64) else {
            throw LocalError.saveFailed("保存证件照失败")
        }
        return result
    }
}

// MARK: - 导入解析（本地规则，不再调 AI）

enum ImportService {
    static func parse(text: String) async throws -> ResumeData {
        LocalResumeParser.parse(text)
    }
}

// MARK: - 导出（本地生成）

enum ExportService {
    /// 返回文件字节与建议文件名；fontFamily 仅 docx 需要。
    static func export(resumeId: String, format: String, fontFamily: String? = nil) async throws -> (Data, String?) {
        let db = LocalDatabase.shared
        guard let record = db.detail(id: resumeId) else {
            throw LocalError.notFound("简历不存在或已删除")
        }
        let font = fontFamily ?? FontDetector.fallbackFamily
        let filename: String
        let bytes: Data
        switch format.lowercased() {
        case "docx":
            var photoData: Data?
            if let base64 = db.getPhoto(resumeId: resumeId)?.data {
                photoData = Data(base64Encoded: base64)
            }
            bytes = LocalDocxExporter.export(data: record.data, photoJPEG: photoData, fontFamily: font)
            filename = "简历-\(record.title)-\(DateFormatting.fileDate()).docx"
        case "pdf":
            bytes = LocalPdfExporter.export(data: record.data, fontFamily: font)
            filename = "简历-\(record.title)-\(DateFormatting.fileDate()).pdf"
        default:
            throw LocalError.unsupported("不支持的导出格式：\(format)")
        }
        return (bytes, filename)
    }
}

// MARK: - 备份（本地全量 JSON）

enum BackupService {
    static func download() async throws -> (Data, String?) {
        let snapshot = LocalDatabase.shared.exportSnapshot()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot)
        return (data, "myresume-backup-\(DateFormatting.fileDate()).json")
    }

    static func validate(fileData: Data) async throws -> SnapshotSummary {
        let snapshot = try decodeSnapshot(fileData)
        return SnapshotSummary(users: 1, resumes: snapshot.resumes.count,
                               photos: snapshot.resumes.filter { $0.photoBase64 != nil }.count
                                + snapshot.versions.filter { $0.photoBase64 != nil }.count,
                               versions: snapshot.versions.count)
    }

    static func `import`(fileData: Data) async throws -> SnapshotSummary {
        let snapshot = try decodeSnapshot(fileData)
        let summary = LocalDatabase.shared.importSnapshot(snapshot)
        guard summary.users > 0 else {
            throw LocalError.saveFailed("导入失败，原数据已保留。请检查备份文件是否完整后重试。")
        }
        NotificationCenter.default.post(name: .resumeDataDidChange, object: nil)
        return summary
    }

    static func clearAll() async throws {
        try LocalDatabase.shared.resetAll()
        NotificationCenter.default.post(name: .resumeDataDidChange, object: nil)
    }

    private static func decodeSnapshot(_ data: Data) throws -> BackupSnapshot {
        do {
            return try JSONDecoder().decode(BackupSnapshot.self, from: data)
        } catch {
            throw LocalError.saveFailed("备份文件无法识别：\(error.localizedDescription)")
        }
    }
}

// MARK: - 本地错误

enum LocalError: Error, LocalizedError {
    case notFound(String)
    case saveFailed(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let m), .saveFailed(let m), .unsupported(let m): return m
        }
    }
}
