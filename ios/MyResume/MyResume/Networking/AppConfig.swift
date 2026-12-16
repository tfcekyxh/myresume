import Foundation

/// 服务端地址配置。
///
/// Web 版前端与后端同源部署，接口用相对路径 `/api` 即可；iOS App 是独立进程，
/// 必须知道服务端的绝对地址。默认值指向本机开发服务，用户可在「设置」里改成
/// 局域网地址或线上域名（Railway 部署地址）。这是 Web → 原生无法直接照搬的一点。
enum AppConfig {
    private static let baseURLKey = "api.baseURL"
    static let defaultBaseURL = "http://localhost:3000"

    /// UI 测试注入服务端的开关。测试进程通过 launchEnvironment 设置，
    /// 只覆盖「读」的结果，不写回 UserDefaults，避免测试之间串数据。
    static let baseURLEnvironmentKey = "MYRESUME_BASE_URL"

    static var baseURL: String {
        get {
            // 测试覆盖优先级最高：E2E 里让 App 连测试专用后端。
            if let override = ProcessInfo.processInfo.environment[baseURLEnvironmentKey],
               !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return override.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let saved = UserDefaults.standard.string(forKey: baseURLKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (saved?.isEmpty == false ? saved : nil) ?? defaultBaseURL
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(trimmed.isEmpty ? defaultBaseURL : trimmed, forKey: baseURLKey)
        }
    }

    /// 地址是否合法：必须带 http/https scheme。给登录页即时校验用。
    static func isValidBaseURL(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host != nil
    }

    /// 默认地址是 localhost，真机上指向手机自身；提示用户改成局域网 / 线上地址。
    static var isLocalhostDefault: Bool {
        let base = normalizedBaseURL.lowercased()
        return base.hasPrefix("http://localhost") || base.hasPrefix("http://127.0.0.1")
    }

    /// 归一化成不含结尾斜杠的地址，拼路径时不会出现 `//api`。
    static var normalizedBaseURL: String {
        baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
    }

    /// 仅在的值为 http 且非 localhost 时提示需要 ATS 例外；https 无需配置。
    static var needsAppTransportSecurityException: Bool {
        normalizedBaseURL.hasPrefix("http://")
            && !normalizedBaseURL.contains("localhost")
            && !normalizedBaseURL.contains("127.0.0.1")
    }

    // 「最近编辑的简历」按用户名分开存，对应 Web 的 last-resume.ts（localStorage）。
    private static func lastResumeKey(_ username: String) -> String {
        "last-resume-id:\(username)"
    }

    static func rememberLastResume(_ username: String, resumeId: String) {
        UserDefaults.standard.set(resumeId, forKey: lastResumeKey(username))
    }

    static func forgetLastResume(_ username: String, resumeId: String) {
        let key = lastResumeKey(username)
        if UserDefaults.standard.string(forKey: key) == resumeId {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// 登录后的默认入口：有最近编辑记录则进那份的编辑页，否则进列表。
    static func lastResumeId(for username: String) -> String? {
        UserDefaults.standard.string(forKey: lastResumeKey(username))
    }
}
