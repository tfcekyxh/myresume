import Foundation

#if DEBUG
/// E2E 测试用的内存后端：拦截 `/api/*`，按接口契约返回固定数据。
///
/// 由 `APIClient` 在检测到 `MYRESUME_MOCK_API=1`（UI 测试通过 launchEnvironment 注入）时
/// 注册到 URLSession 的 protocolClasses。只在 DEBUG 构建存在，Release 里不编译，
/// 不会把测试后门带进真机 IPA。
///
/// 状态存在进程内单例，UI 测试用 `MYRESUME_E2E_SCENARIO` 选择预置数据：
/// - `empty`（默认）：未登录、无简历
/// - `seeded`：已登录、有 1 份简历 + 1 条版本
final class MockAPIURLProtocol: URLProtocol {
    static let enabledKey = "MYRESUME_MOCK_API"
    static let scenarioKey = "MYRESUME_E2E_SCENARIO"

    private static let lock = NSLock()
    private static var user: [String: Any]? = nil
    private static var resumes: [[String: Any]] = []
    private static var drafts: [String: [String: Any]] = [:]
    private static var versions: [String: [[String: Any]]] = [:]
    private static var scenarioInitialized = false

    /// 每次 UI 测试启动时重置内存状态。
    static func reset() {
        lock.lock(); defer { lock.unlock() }
        let scenario = ProcessInfo.processInfo.environment[scenarioKey] ?? "empty"
        user = nil
        resumes = []
        drafts = [:]
        versions = [:]
        if scenario == "seeded" {
            user = ["id": "u-e2e", "username": "e2e-tester", "isAdmin": true]
            let id = "r-e2e-1"
            resumes = [["id": id, "title": "测试简历", "updatedAt": "2026-01-01T00:00:00.000Z"]]
            var data = emptyResumeJSON()
            data["basic"] = ["name": "测试用户", "intention": "前端工程师", "gender": "",
                             "age": "", "phone": "13800000000", "email": "e2e@example.com"]
            data["education"] = [["school": "测试大学", "degree": "本科", "major": "计算机", "period": "2020-2024"]]
            data["skills"] = [["text": "Swift"], ["text": "React"]]
            drafts[id] = data
            versions[id] = [["id": "v-e2e-1", "note": "初始版本", "createdAt": "2026-01-02T00:00:00.000Z"]]
        }
        scenarioInitialized = true
    }

    private static func emptyResumeJSON() -> [String: Any] {
        ["basic": ["name": "", "intention": "", "gender": "", "age": "", "phone": "", "email": ""],
         "education": [], "skills": [], "work": [], "internship": [], "projects": [], "footer": ""]
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard ProcessInfo.processInfo.environment[enabledKey] == "1",
              let path = request.url?.path, path.hasPrefix("/api/") else { return false }
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if !Self.scenarioInitialized { Self.reset() }
        guard let url = request.url, let method = request.httpMethod else { return }
        let path = url.path
        let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]

        Self.lock.lock()
        let result = Self.handle(method: method, path: path, body: body, request: request)
        Self.lock.unlock()

        let status = result.status
        let contentType = result.contentType
        let payload = result.data
        var headers = ["Content-Type": contentType]
        if let disposition = result.disposition { headers["Content-Disposition"] = disposition }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: payload)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    // MARK: - 路由

    private struct Result {
        let status: Int
        let data: Data
        let contentType: String
        var disposition: String? = nil
    }

    private static func json(_ obj: Any, status: Int = 200) -> Result {
        let data = try? JSONSerialization.data(withJSONObject: obj)
        return Result(status: status, data: data ?? Data(), contentType: "application/json")
    }

    private static func error(_ message: String, status: Int) -> Result {
        json(["error": message], status: status)
    }

    private static func segments(_ path: String) -> [String] {
        path.replacingOccurrences(of: "/api", with: "")
            .split(separator: "/").map(String.init)
    }

    private static func handle(method: String, path: String, body: [String: Any], request: URLRequest) -> Result {
        let parts = segments(path) // e.g. ["resumes", "r-1", "draft"]

        // --- 认证 ---
        if parts == ["auth", "me"] {
            if let user { return json(user) }
            return error("未登录", status: 401)
        }
        if parts == ["auth", "login"] || parts == ["auth", "register"] {
            let username = body["username"] as? String ?? ""
            let password = body["password"] as? String ?? ""
            if username.isEmpty || password.isEmpty {
                return error("请填写用户名和密码", status: 400)
            }
            let isAdmin = username == "e2e-admin"
            user = ["id": "u-e2e", "username": username, "isAdmin": isAdmin]
            return json(user!)
        }
        if parts == ["auth", "logout"] {
            user = nil
            return json(["ok": true])
        }

        // 受保护接口统一鉴权
        if user == nil { return error("未登录", status: 401) }

        // --- 简历列表 / 详情 ---
        if parts == ["resumes"] && method == "GET" { return json(resumes) }
        if parts == ["resumes"] && method == "POST" {
            let title = body["title"] as? String ?? ""
            if title.isEmpty { return error("请填写简历名称", status: 400) }
            let id = "r-\(UUID().uuidString)"
            resumes.insert(["id": id, "title": title, "updatedAt": "2026-01-01T00:00:00.000Z"], at: 0)
            drafts[id] = emptyResumeJSON()
            return json(["id": id, "title": title, "updatedAt": "2026-01-01T00:00:00.000Z"])
        }
        if parts.count == 2 && parts[0] == "resumes" {
            let id = parts[1]
            guard let index = resumes.firstIndex(where: { $0["id"] as? String == id }) else {
                return error("简历不存在", status: 404)
            }
            switch method {
            case "GET":
                var record: [String: Any] = resumes[index]
                record["data"] = drafts[id] ?? emptyResumeJSON()
                record["photoId"] = NSNull()
                record["lastArchivedAt"] = NSNull()
                return json(record)
            case "PATCH":
                resumes[index]["title"] = body["title"] as? String ?? resumes[index]["title"] as? String ?? ""
                return json(resumes[index])
            case "DELETE":
                resumes.remove(at: index)
                drafts[id] = nil
                versions[id] = nil
                return json(["ok": true])
            default: break
            }
        }
        // 草稿
        if parts.count == 3 && parts[0] == "resumes" && parts[2] == "draft" && method == "PATCH" {
            let id = parts[1]
            guard resumes.contains(where: { $0["id"] as? String == id }) else { return error("简历不存在", status: 404) }
            guard let data = body["data"] as? [String: Any] else { return error("格式不正确", status: 400) }
            drafts[id] = data
            return json(["id": id, "updatedAt": "2026-01-02T00:00:00.000Z"])
        }

        // --- 版本 ---
        if parts.count == 3 && parts[0] == "resumes" && parts[2] == "versions" {
            let id = parts[1]
            if method == "GET" { return json(versions[id] ?? []) }
            if method == "POST" {
                let note = body["note"] as? String ?? ""
                let version: [String: Any] = ["id": "v-\(UUID().uuidString)", "note": note,
                                               "createdAt": "2026-01-02T00:00:00.000Z"]
                versions[id, default: []].append(version)
                return json(version)
            }
        }
        if parts.count == 4 && parts[0] == "resumes" && parts[2] == "versions" {
            let id = parts[1], vid = parts[3]
            if method == "DELETE" {
                versions[id]?.removeAll { $0["id"] as? String == vid }
                return json(["ok": true])
            }
            if method == "GET" {
                let note = versions[id]?.first { $0["id"] as? String == vid }?["note"] as? String ?? ""
                return json(["id": vid, "note": note, "createdAt": "2026-01-02T00:00:00.000Z",
                             "snapshot": drafts[id] ?? emptyResumeJSON(), "photo": NSNull()])
            }
        }
        // POST /api/resumes/:id/versions/:vid/restore → 用快照覆盖草稿
        if parts.count == 5 && parts[0] == "resumes" && parts[2] == "versions" && parts[4] == "restore" {
            let id = parts[1]
            drafts[id] = emptyResumeJSON()
            return json(["ok": true])
        }

        // --- 导入 ---
        if parts == ["import", "parse"] && method == "POST" {
            return json(["data": emptyResumeJSON()])
        }

        // --- 导出：返回最小 zip 字节，UI 测试只验证分享面板出现 ---
        if parts.count == 4 && parts[0] == "resumes" && parts[2] == "export" {
            let bytes = "mock-file".data(using: .utf8)!
            return Result(status: 200, data: bytes, contentType: "application/octet-stream",
                          disposition: "attachment; filename=\"resume.docx\"; filename*=UTF-8''resume.docx")
        }

        // --- 备份 ---
        if parts == ["admin", "backup"] && method == "GET" {
            return Result(status: 200, data: Data([0x01, 0x02]), contentType: "application/octet-stream",
                          disposition: "attachment; filename=\"backup.sqlite\"")
        }
        if parts == ["admin", "backup", "validate"] || parts == ["admin", "backup", "import"] {
            return json(["users": 1, "resumes": 1, "photos": 0, "versions": 1])
        }

        return error("未实现的 mock 接口：\(method) \(path)", status: 404)
    }
}
#endif
