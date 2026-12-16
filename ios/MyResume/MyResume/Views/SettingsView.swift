import SwiftUI

/// 设置页：配置服务端地址。
/// 这是原生版相对 Web 版新增的页面——Web 前后端同源，无需此项；App 必须知道连哪台服务。
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    @State private var baseURL = AppConfig.baseURL

    var body: some View {
        NavigationStack {
            Form {
                Section("服务端") {
                    Field("接口地址") {
                        TextField("http://192.168.1.10:3000", text: $baseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .textFieldStyle(.roundedBorder)
                    }
                    Text("填写后端服务根地址，不含 /api 与结尾斜杠。手机上调试请把 localhost 换成电脑的局域网 IP，并确保手机与电脑同网络。线上填 Railway 分配的 https 域名。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if AppConfig.needsAppTransportSecurityException {
                    Section {
                        Label("使用 http 局域网地址需已在 Info.plist 开启 NSAllowsLocalNetworking",
                              systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Button("保存并重新登录") {
                        AppConfig.baseURL = baseURL
                        Task {
                            await appState.logout()
                            dismiss()
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                Section("当前账号") {
                    Text(appState.currentUser?.username ?? "未登录")
                    if appState.isAdmin {
                        Label("管理员", systemImage: "shield.checkered")
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
