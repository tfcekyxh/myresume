import SwiftUI

/// 根视图：对应 App.tsx 的鉴权路由守卫。
/// 未登录 → LoginView；已登录 → 主导航（简历列表为根，push 编辑/版本/备份）。
struct RootView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Group {
            if appState.isCheckingSession {
                LoadingView()
            } else if appState.currentUser == nil {
                LoginView()
            } else {
                MainNavigationView()
            }
        }
        .animation(.default, value: appState.isCheckingSession)
    }
}

/// 主导航栈。Web 用 react-router 的 /resumes、/resumes/:id/edit 等路径；
/// iOS 用 NavigationStack + navigationDestination 做同等的层级 push。
struct MainNavigationView: View {
    @EnvironmentObject var appState: AppState
    @State private var path = NavigationPath()
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            ResumeListView(path: $path)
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
                    SettingsView()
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
