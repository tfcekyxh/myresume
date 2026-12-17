import Foundation

/// 统一的异步操作状态，供服务层、视图模型与视图共用。
enum AsyncState {
    case idle, busy, done
}

/// 兼容旧代码里可能出现的错误类型；本地版主要用 LocalError。
struct APIError: Error, LocalizedError {
    let status: Int
    let message: String
    let issues: [String]?

    init(status: Int, message: String, issues: [String]? = nil) {
        self.status = status
        self.message = message
        self.issues = issues
    }

    var errorDescription: String? { message }
    var isUnauthorized: Bool { status == 401 }
}

/// 把任意错误转成可展示的中文文案。放在 Foundation 层，避免状态/服务依赖 UI 文件。
func errorMessage(_ error: Error) -> String {
    if let api = error as? APIError { return api.message }
    return error.localizedDescription
}

/// 整库数据发生变化（导入备份 / 清空数据）后发出，通知列表页重新加载。
extension Notification.Name {
    static let resumeDataDidChange = Notification.Name("resumeDataDidChange")
}
