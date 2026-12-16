import Foundation

/// 本地偏好设置：只保留「最近编辑的简历」记忆，对应 Web 的 last-resume.ts。
/// 本地版是单用户，用固定 key 即可，不再有服务端地址概念。
enum AppConfig {
    private static let lastResumeKey = "last-resume-id:local"

    static func rememberLastResume(_ username: String, resumeId: String) {
        UserDefaults.standard.set(resumeId, forKey: lastResumeKey)
    }

    static func forgetLastResume(_ username: String, resumeId: String) {
        if UserDefaults.standard.string(forKey: lastResumeKey) == resumeId {
            UserDefaults.standard.removeObject(forKey: lastResumeKey)
        }
    }

    static func lastResumeId(for username: String) -> String? {
        UserDefaults.standard.string(forKey: lastResumeKey)
    }
}
