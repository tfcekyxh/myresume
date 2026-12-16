import Foundation
import SwiftUI

/// 全局登录态。对应 Web 的 useCurrentUser / useLogin / useRegister / useLogout。
/// 启动时用 /auth/me 探测会话（cookie 由 URLSession 自动携带），401 视为未登录。
@MainActor
final class AppState: ObservableObject {
    @Published var currentUser: CurrentUser?
    @Published var isCheckingSession = true
    @Published var serverError: String?

    /// App 启动 / 重新进入前台时调用，恢复会话。
    func restoreSession() async {
        isCheckingSession = true
        defer { isCheckingSession = false }
        do {
            currentUser = try await AuthService.currentUser()
        } catch {
            // 网络失败等：不清空已登录态，仅记录，避免把用户误踢下线
            if let apiError = error as? APIError {
                serverError = apiError.message
            }
        }
    }

    func login(username: String, password: String) async throws {
        let user = try await AuthService.login(username: username, password: password)
        currentUser = user
        serverError = nil
    }

    func register(username: String, password: String) async throws {
        let user = try await AuthService.register(username: username, password: password)
        currentUser = user
        serverError = nil
    }

    func logout() async {
        do {
            try await AuthService.logout()
        } catch {
            // 即便服务端登出失败，也清空本地状态与 cookie，保证 UI 回到登录页
        }
        APIClient.shared.clearCookies()
        currentUser = nil
    }

    var isAdmin: Bool { currentUser?.isAdmin ?? false }
}
