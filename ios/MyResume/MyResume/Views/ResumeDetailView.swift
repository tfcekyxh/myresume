import SwiftUI

/// 单份简历容器，对应 Web 的 ResumeGate + ResumeTabs。
/// 用 Picker 分段控件在「正在编辑」与「已归档的简历版本」间切换，
/// 等价 Web 的两个 tab（/edit 与 /versions）。
struct ResumeDetailView: View {
    @EnvironmentObject var appState: AppState
    @Binding var path: NavigationPath
    let resumeId: String
    let title: String
    @State private var tab: DetailTab

    init(resumeId: String, title: String, initialTab: DetailTab, path: Binding<NavigationPath>) {
        self.resumeId = resumeId
        self.title = title
        self._tab = State(initialValue: initialTab)
        self._path = path
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("简历视图", selection: $tab) {
                Text("正在编辑").tag(DetailTab.edit)
                Text("已归档的简历版本").tag(DetailTab.versions)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("detail.tabs")
            .padding(.horizontal)
            .padding(.top, 8)

            switch tab {
            case .edit:
                EditResumeView(resumeId: resumeId, title: title, path: $path)
            case .versions:
                VersionsView(resumeId: resumeId, title: title, path: $path)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let username = appState.currentUser?.username {
                AppConfig.rememberLastResume(username, resumeId: resumeId)
            }
        }
    }
}

enum DetailTab: Hashable {
    case edit, versions
}
