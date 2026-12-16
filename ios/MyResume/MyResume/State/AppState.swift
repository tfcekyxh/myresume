import Foundation
import SwiftUI

/// 本地版全局状态：单用户、无需登录。保留 currentUser 只为 UI 显示与管理员入口判断，
/// 本地版把当前用户视作管理员（所有数据都在本机，无权限隔离需求）。
@MainActor
final class AppState: ObservableObject {
    @Published var currentUser: CurrentUser? = CurrentUser(id: "local", username: "本地", isAdmin: true)

    var isAdmin: Bool { currentUser?.isAdmin ?? true }
}
