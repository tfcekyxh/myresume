import SwiftUI

/// 根视图：本地版无需登录，直接进入主导航（简历列表为根，push 编辑/版本/备份）。
struct RootView: View {
    var body: some View {
        MainNavigationView()
    }
}

/// 主导航栈。Web 用 react-router 的 /resumes、/resumes/:id/edit 等路径；
/// iOS 用 NavigationStack + navigationDestination 做同等的层级 push。
struct MainNavigationView: View {
    @EnvironmentObject var appState: AppState
    @State private var path = NavigationPath()
    @State private var showSettings = false
    /// 冷启动只自动进一次最近编辑的简历；之后从设置/备份页返回不再跳。
    @State private var didInitialJump = false

    var body: some View {
        NavigationStack(path: $path) {
            ResumeListView(path: $path, didInitialJump: $didInitialJump)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .edit(let id, let title):
                        ResumeDetailView(resumeId: id, title: title, initialTab: .edit, path: $path)
                    case .versions(let id, let title):
                        ResumeDetailView(resumeId: id, title: title, initialTab: .versions, path: $path)
                    case .admin:
                        AdminBackupView()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityIdentifier("root.settings")
                    }
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView(path: $path)
                }
        }
    }
}

/// 导航路由，等价于 Web 的几个受保护路由。
enum Route: Hashable {
    case edit(id: String, title: String)
    case versions(id: String, title: String)
    case admin
}
