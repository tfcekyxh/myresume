import Foundation
import SQLite3

/// 本地数据库：把整个后端搬进 App，用系统自带的 SQLite3，零第三方依赖。
///
/// 数据全部落在 App 沙盒的 Documents/myresume.sqlite3，不联网、不登录。
/// 两张表对应 Web 端的 resumes 与 resume_versions：
/// - resumes：简历主体 + 当前草稿 JSON + 证件照 base64
/// - resume_versions：手动存档的只读快照 + 当时的证件照
///
/// 所有方法同步执行；服务层仍保留 async throws 签名，视图层无需改动。
final class LocalDatabase {
    static let shared = LocalDatabase()

    private var db: OpaquePointer?
    private let lock = NSLock()

    private init() {
        open()
        createTables()
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    // MARK: - 初始化

    private var databaseURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("myresume.sqlite3")
    }

    private func open() {
        let path = databaseURL.path
        let rc = path.withCString { sqlite3_open_v2($0, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) }
        if rc != SQLITE_OK {
            NSLog("[LocalDB] 打开失败 rc=\(rc)")
        }
    }

    private func createTables() {
        let sql = """
        CREATE TABLE IF NOT EXISTS resumes (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            data_json TEXT NOT NULL,
            photo_base64 TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            last_archived_at TEXT
        );
        CREATE TABLE IF NOT EXISTS resume_versions (
            id TEXT PRIMARY KEY,
            resume_id TEXT NOT NULL,
            note TEXT,
            created_at TEXT NOT NULL,
            snapshot_json TEXT NOT NULL,
            photo_base64 TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_versions_resume ON resume_versions(resume_id);
        """
        exec(sql)
    }

    /// 供「清空数据」使用：关库、删文件、重开。
    func resetAll() throws {
        lock.lock(); defer { lock.unlock() }
        if let db { sqlite3_close(db); self.db = nil }
        let url = databaseURL
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + "-wal"))
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + "-shm"))
        open()
        createTables()
    }

    // MARK: - 底层封装

    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func exec(_ sql: String) {
        var err: UnsafeMutablePointer<Int8>?
        let rc = sql.withCString { sqlite3_exec(db, $0, nil, nil, &err) }
        if rc != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? "未知错误"
            NSLog("[LocalDB] exec 失败: \(msg)")
            sqlite3_free(err)
        }
    }

    private func prepare(_ sql: String) -> OpaquePointer? {
        var stmt: OpaquePointer?
        let rc = sql.withCString { sqlite3_prepare_v2(db, $0, -1, &stmt, nil) }
        if rc != SQLITE_OK {
            NSLog("[LocalDB] prepare 失败 rc=\(rc): \(errorMessage)")
        }
        return stmt
    }

    private var errorMessage: String {
        guard let db, let raw = sqlite3_errmsg(db) else { return "未知错误" }
        return String(cString: raw)
    }

    private func bind(_ stmt: OpaquePointer?, _ index: Int32, _ text: String?) {
        if let text {
            text.withCString { sqlite3_bind_text(stmt, index, $0, -1, transient) }
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func column(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard let raw = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: raw)
    }

    // MARK: - 时间

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static func nowISO() -> String { isoFormatter.string(from: Date()) }

    // MARK: - JSON

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func encodeData(_ data: ResumeData) -> String {
        guard let bytes = try? Self.encoder.encode(data),
              let s = String(data: bytes, encoding: .utf8) else { return "{}" }
        return s
    }

    private func decodeData(_ json: String?) -> ResumeData {
        guard let json, let bytes = json.data(using: .utf8),
              let data = try? Self.decoder.decode(ResumeData.self, from: bytes) else {
            return .empty()
        }
        return data
    }

    // MARK: - Row 映射

    private func resumeListItem(_ stmt: OpaquePointer?) -> ResumeListItem {
        ResumeListItem(
            id: column(stmt, 0) ?? "",
            title: column(stmt, 1) ?? "",
            updatedAt: column(stmt, 2) ?? ""
        )
    }

    private func resumeRecord(_ stmt: OpaquePointer?) -> ResumeRecord {
        let resumeId = column(stmt, 0) ?? ""
        return ResumeRecord(
            id: resumeId,
            title: column(stmt, 1) ?? "",
            data: decodeData(column(stmt, 2)),
            // photoId 必须由简历 id 派生；用 base64 内容拼会得到超长且每次都变的值。
            // column 3 仅用来判断"有没有照片"，真正的 id 用简历 id。
            photoId: column(stmt, 3).map { _ in "photo-" + resumeId },
            updatedAt: column(stmt, 4) ?? "",
            lastArchivedAt: column(stmt, 5)
        )
    }

    // MARK: - 简历 CRUD

    func listResumes() -> [ResumeListItem] {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("SELECT id, title, updated_at FROM resumes ORDER BY updated_at DESC") else { return [] }
        defer { sqlite3_finalize(stmt) }
        var result: [ResumeListItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW { result.append(resumeListItem(stmt)) }
        return result
    }

    func detail(id: String) -> ResumeRecord? {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("SELECT id, title, data_json, photo_base64, updated_at, last_archived_at FROM resumes WHERE id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, id)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return resumeRecord(stmt)
    }

    func createResume(title: String) -> ResumeListItem {
        lock.lock(); defer { lock.unlock() }
        let id = UUID().uuidString
        let now = Self.nowISO()
        guard let stmt = prepare("INSERT INTO resumes (id, title, data_json, created_at, updated_at) VALUES (?, ?, ?, ?, ?)") else {
            return ResumeListItem(id: id, title: title, updatedAt: now)
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, id)
        bind(stmt, 2, title)
        bind(stmt, 3, encodeData(.empty()))
        bind(stmt, 4, now)
        bind(stmt, 5, now)
        sqlite3_step(stmt)
        return ResumeListItem(id: id, title: title, updatedAt: now)
    }

    func renameResume(id: String, title: String) -> ResumeListItem? {
        lock.lock(); defer { lock.unlock() }
        let now = Self.nowISO()
        guard let stmt = prepare("UPDATE resumes SET title = ?, updated_at = ? WHERE id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, title)
        bind(stmt, 2, now)
        bind(stmt, 3, id)
        sqlite3_step(stmt)
        guard sqlite3_changes(db) > 0 else { return nil }
        return ResumeListItem(id: id, title: title, updatedAt: now)
    }

    func deleteResume(id: String) {
        lock.lock(); defer { lock.unlock() }
        exec("DELETE FROM resumes WHERE id = '\(id)'; DELETE FROM resume_versions WHERE resume_id = '\(id)';")
    }

    func saveDraft(id: String, data: ResumeData) -> DraftSaveResponse? {
        lock.lock(); defer { lock.unlock() }
        let now = Self.nowISO()
        guard let stmt = prepare("UPDATE resumes SET data_json = ?, updated_at = ? WHERE id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, encodeData(data))
        bind(stmt, 2, now)
        bind(stmt, 3, id)
        sqlite3_step(stmt)
        guard sqlite3_changes(db) > 0 else { return nil }
        return DraftSaveResponse(id: id, updatedAt: now)
    }

    // MARK: - 照片

    func getPhoto(resumeId: String) -> PhotoRecord? {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("SELECT photo_base64 FROM resumes WHERE id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, resumeId)
        guard sqlite3_step(stmt) == SQLITE_ROW, let data = column(stmt, 0) else { return nil }
        return PhotoRecord(id: "photo-" + resumeId, data: data)
    }

    func setPhoto(resumeId: String, base64: String) -> IdResponse? {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("UPDATE resumes SET photo_base64 = ?, updated_at = ? WHERE id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, base64)
        bind(stmt, 2, Self.nowISO())
        bind(stmt, 3, resumeId)
        sqlite3_step(stmt)
        guard sqlite3_changes(db) > 0 else { return nil }
        return IdResponse(id: "photo-" + resumeId)
    }

    // MARK: - 版本

    func listVersions(resumeId: String) -> [VersionSummary] {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("SELECT id, note, created_at FROM resume_versions WHERE resume_id = ? ORDER BY created_at DESC") else { return [] }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, resumeId)
        var result: [VersionSummary] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            result.append(VersionSummary(id: column(stmt, 0) ?? "", note: column(stmt, 1), createdAt: column(stmt, 2) ?? ""))
        }
        return result
    }

    func versionDetail(resumeId: String, versionId: String) -> VersionDetail? {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("SELECT id, note, created_at, snapshot_json, photo_base64 FROM resume_versions WHERE id = ? AND resume_id = ?") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, versionId)
        bind(stmt, 2, resumeId)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let photoData = column(stmt, 4)
        return VersionDetail(
            id: column(stmt, 0) ?? "",
            note: column(stmt, 1),
            createdAt: column(stmt, 2) ?? "",
            snapshot: decodeData(column(stmt, 3)),
            photoId: photoData.map { _ in "photo-" + versionId },
            photo: photoData.map { PhotoRecord(id: "photo-" + versionId, data: $0) }
        )
    }

    func createVersion(resumeId: String, note: String, data: ResumeData, photoBase64: String?) -> VersionSummary? {
        lock.lock(); defer { lock.unlock() }
        let id = UUID().uuidString
        let now = Self.nowISO()
        guard let stmt = prepare("INSERT INTO resume_versions (id, resume_id, note, created_at, snapshot_json, photo_base64) VALUES (?, ?, ?, ?, ?, ?)") else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, id)
        bind(stmt, 2, resumeId)
        bind(stmt, 3, note.isEmpty ? nil : note)
        bind(stmt, 4, now)
        bind(stmt, 5, encodeData(data))
        bind(stmt, 6, photoBase64)
        sqlite3_step(stmt)
        // 更新最近存档时间
        exec("UPDATE resumes SET last_archived_at = '\(now)' WHERE id = '\(resumeId)';")
        return VersionSummary(id: id, note: note.isEmpty ? nil : note, createdAt: now)
    }

    func deleteVersion(resumeId: String, versionId: String) {
        lock.lock(); defer { lock.unlock() }
        guard let stmt = prepare("DELETE FROM resume_versions WHERE id = ? AND resume_id = ?") else { return }
        defer { sqlite3_finalize(stmt) }
        bind(stmt, 1, versionId)
        bind(stmt, 2, resumeId)
        sqlite3_step(stmt)
    }

    func restoreVersion(resumeId: String, versionId: String) {
        lock.lock(); defer { lock.unlock() }
        // 读出快照
        guard let q = prepare("SELECT snapshot_json, photo_base64 FROM resume_versions WHERE id = ? AND resume_id = ?") else { return }
        bind(q, 1, versionId)
        bind(q, 2, resumeId)
        var snapshot: String?
        var photo: String?
        if sqlite3_step(q) == SQLITE_ROW {
            snapshot = column(q, 0)
            photo = column(q, 1)
        }
        sqlite3_finalize(q)
        guard let snapshot else { return }
        // 覆盖草稿
        guard let u = prepare("UPDATE resumes SET data_json = ?, photo_base64 = ?, updated_at = ? WHERE id = ?") else { return }
        defer { sqlite3_finalize(u) }
        bind(u, 1, snapshot)
        bind(u, 2, photo)
        bind(u, 3, Self.nowISO())
        bind(u, 4, resumeId)
        sqlite3_step(u)
    }

    // MARK: - 备份（导出 / 导入全量）

    func exportSnapshot() -> BackupSnapshot {
        lock.lock(); defer { lock.unlock() }
        var resumes: [BackupResume] = []
        if let stmt = prepare("SELECT id, title, data_json, photo_base64, created_at, updated_at, last_archived_at FROM resumes") {
            while sqlite3_step(stmt) == SQLITE_ROW {
                resumes.append(BackupResume(
                    id: column(stmt, 0) ?? "", title: column(stmt, 1) ?? "",
                    dataJson: column(stmt, 2) ?? "{}", photoBase64: column(stmt, 3),
                    createdAt: column(stmt, 4) ?? "", updatedAt: column(stmt, 5) ?? "",
                    lastArchivedAt: column(stmt, 6)))
            }
            sqlite3_finalize(stmt)
        }
        var versions: [BackupVersion] = []
        if let stmt = prepare("SELECT id, resume_id, note, created_at, snapshot_json, photo_base64 FROM resume_versions") {
            while sqlite3_step(stmt) == SQLITE_ROW {
                versions.append(BackupVersion(
                    id: column(stmt, 0) ?? "", resumeId: column(stmt, 1) ?? "",
                    note: column(stmt, 2), createdAt: column(stmt, 3) ?? "",
                    snapshotJson: column(stmt, 4) ?? "{}", photoBase64: column(stmt, 5)))
            }
            sqlite3_finalize(stmt)
        }
        return BackupSnapshot(resumes: resumes, versions: versions)
    }

    func importSnapshot(_ snapshot: BackupSnapshot) -> SnapshotSummary {
        lock.lock(); defer { lock.unlock() }
        // 事务包裹：先删后插若中途失败，必须整批回滚，否则原数据被清空、新数据只导入一半。
        exec("BEGIN TRANSACTION;")
        var ok = true
        exec("DELETE FROM resumes; DELETE FROM resume_versions;")

        var photoCount = 0
        for r in snapshot.resumes {
            guard let stmt = prepare("INSERT INTO resumes (id, title, data_json, photo_base64, created_at, updated_at, last_archived_at) VALUES (?, ?, ?, ?, ?, ?, ?)") else { ok = false; break }
            bind(stmt, 1, r.id); bind(stmt, 2, r.title); bind(stmt, 3, r.dataJson)
            bind(stmt, 4, r.photoBase64); bind(stmt, 5, r.createdAt); bind(stmt, 6, r.updatedAt)
            bind(stmt, 7, r.lastArchivedAt)
            let rc = sqlite3_step(stmt)
            sqlite3_finalize(stmt)
            if rc != SQLITE_DONE { ok = false; break }
            if r.photoBase64 != nil { photoCount += 1 }
        }
        var versionPhoto = 0
        if ok {
            for v in snapshot.versions {
                guard let stmt = prepare("INSERT INTO resume_versions (id, resume_id, note, created_at, snapshot_json, photo_base64) VALUES (?, ?, ?, ?, ?, ?)") else { ok = false; break }
                bind(stmt, 1, v.id); bind(stmt, 2, v.resumeId); bind(stmt, 3, v.note)
                bind(stmt, 4, v.createdAt); bind(stmt, 5, v.snapshotJson); bind(stmt, 6, v.photoBase64)
                let rc = sqlite3_step(stmt)
                sqlite3_finalize(stmt)
                if rc != SQLITE_DONE { ok = false; break }
                if v.photoBase64 != nil { versionPhoto += 1 }
            }
        }
        exec(ok ? "COMMIT;" : "ROLLBACK;")
        guard ok else {
            // 返回 0 让上层能识别失败（正常导入至少有库结构）
            return SnapshotSummary(users: 0, resumes: 0, photos: 0, versions: 0)
        }
        return SnapshotSummary(users: 1, resumes: snapshot.resumes.count,
                               photos: photoCount + versionPhoto, versions: snapshot.versions.count)
    }
}

// MARK: - 备份数据模型

struct BackupSnapshot: Codable {
    var version: Int = 1
    var exportedAt: String = LocalDatabase.isoForBackup()
    var resumes: [BackupResume]
    var versions: [BackupVersion]
}

struct BackupResume: Codable {
    var id: String
    var title: String
    var dataJson: String
    var photoBase64: String?
    var createdAt: String
    var updatedAt: String
    var lastArchivedAt: String?
}

struct BackupVersion: Codable {
    var id: String
    var resumeId: String
    var note: String?
    var createdAt: String
    var snapshotJson: String
    var photoBase64: String?
}

private extension LocalDatabase {
    static func isoForBackup() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }
}
