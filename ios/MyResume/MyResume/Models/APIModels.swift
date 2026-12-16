import Foundation

// MARK: - 接口 DTO（与 server/src/routes/* 的 res.json 一一对应）

/// GET /auth/me、POST /auth/login、POST /auth/register 的返回。
struct CurrentUser: Codable, Equatable {
    var id: String
    var username: String
    var isAdmin: Bool
}

/// GET /resumes、POST /resumes 的条目。时间由服务端序列化为 ISO 8601 字符串（timestamp_ms → JSON）。
struct ResumeListItem: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var updatedAt: String
}

/// GET /resumes/:id 的详情。
struct ResumeRecord: Codable, Equatable {
    var id: String
    var title: String
    var data: ResumeData
    var photoId: String?
    var updatedAt: String
    var lastArchivedAt: String?

    /// 草稿最后保存时间晚于最近一次存档时间，说明存档后又有改动。
    var hasUnsavedChanges: Bool {
        guard let archived = lastArchivedAt else { return true }
        return DateFormatting.parse(updatedAt) > DateFormatting.parse(archived)
    }
}

struct VersionSummary: Codable, Identifiable, Equatable {
    var id: String
    var note: String?
    var createdAt: String
}

/// GET /resumes/:id/versions/:versionId 的详情。
struct VersionDetail: Codable, Equatable, Identifiable {
    var id: String
    var note: String?
    var createdAt: String
    var snapshot: ResumeData
    var photoId: String?
    /// 该版本当时的照片内容（base64，无 data URL 前缀）
    var photo: PhotoRecord?

    enum CodingKeys: String, CodingKey {
        case id, note, createdAt, snapshot, photoId, photo
    }

    /// 本地数据库构造用（自定义 init(from:) 后合成的成员初始化器会消失）。
    init(id: String, note: String?, createdAt: String, snapshot: ResumeData,
         photoId: String?, photo: PhotoRecord?) {
        self.id = id
        self.note = note
        self.createdAt = createdAt
        self.snapshot = snapshot
        self.photoId = photoId
        self.photo = photo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        snapshot = try c.decode(ResumeData.self, forKey: .snapshot)
        photoId = try c.decodeIfPresent(String.self, forKey: .photoId)
        // photo 字段服务端在「无照片」时返回 null，decodeIfPresent 同时兼容缺失与 null
        photo = try c.decodeIfPresent(PhotoRecord.self, forKey: .photo)
    }
}

struct PhotoRecord: Codable, Equatable {
    var id: String
    var data: String
}

/// POST /import/parse 的返回：{ data: ResumeData }
struct ImportParseResponse: Codable {
    var data: ResumeData
}

/// GET /admin/backup/validate 与 /import 的返回摘要。
struct SnapshotSummary: Codable, Equatable {
    var users: Int
    var resumes: Int
    var photos: Int
    var versions: Int
}

/// POST /admin/resumes/:id/versions/:versionId/email 的返回。
struct EmailVersionResponse: Codable {
    var ok: Bool
    var to: [String]
}

struct OkResponse: Codable {
    var ok: Bool
}

struct IdResponse: Codable {
    var id: String
}

/// 存档返回的是 VersionSummary；草稿保存返回 { id, updatedAt }。
struct DraftSaveResponse: Codable {
    var id: String
    var updatedAt: String
}

/// 服务端 { error: string, issues?: string[] } 的统一错误体。
struct ErrorBody: Codable {
    var error: String?
    var issues: [String]?
}
