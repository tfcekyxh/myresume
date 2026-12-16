import SwiftUI

/// App 入口。本地版无需登录与会话恢复，直接进主界面。
@main
struct MyResumeApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
        }
    }
}
