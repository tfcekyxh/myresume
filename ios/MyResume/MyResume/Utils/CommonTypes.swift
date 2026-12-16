import Foundation

/// 统一的异步操作状态，供服务层、视图模型与视图共用。
enum AsyncState {
    case idle, busy, done
}

/// 把任意错误转成可展示的中文文案。放在 Foundation 层，避免状态/服务依赖 UI 文件。
func errorMessage(_ error: Error) -> String {
    if let api = error as? APIError { return api.message }
    return error.localizedDescription
}
