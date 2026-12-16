import SwiftUI

/// App 入口，对应 Web 的 main.tsx + App.tsx 的路由根。
/// 会话恢复放在 .task 里；进入前台时再探测一次，覆盖「服务端会话已过期」的情况。
@main
struct MyResumeApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .task {
                    await appState.restoreSession()
                }
        }
    }
}
