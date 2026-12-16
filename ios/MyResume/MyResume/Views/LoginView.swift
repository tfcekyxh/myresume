import SwiftUI

/// 登录 / 注册页，对应 Web 的 LoginPage。
/// 保留原体验：登录页用户名预填 admin；两种模式切换；密码二次确认。
///
/// 真机上的关键差异：App 没有「同源」概念，必须知道服务端绝对地址。
/// 默认 `http://localhost:3000` 在真机上指向手机自身，必然连不上；而原来的设置入口
/// 在登录后的列表页，未登录用户进不去——形成死锁。因此把服务器地址直接放在登录页，
/// 并在连接失败时把当前地址显示出来，让错误可诊断。
struct LoginView: View {
    @EnvironmentObject var appState: AppState
    @State private var mode: AuthMode = .login
    @State private var username = "admin"
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var serverURL = AppConfig.baseURL
    @State private var showServerSettings = false
    @State private var state: AsyncState = .idle
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                        .padding(.top, 40)

                    Text(mode == .login ? "登录" : "注册")
                        .font(.largeTitle.bold())

                    Text(mode == .login ? "登录后编辑简历" : "创建账号后开始编辑简历")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    VStack(spacing: 16) {
                        Field("用户名") {
                            TextField("用户名", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("login.username")
                        }

                        Field("密码") {
                            SecureField("密码", text: $password)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("login.password")
                        }

                        if mode == .register {
                            Field("确认密码") {
                                SecureField("确认密码", text: $confirmPassword)
                                    .textFieldStyle(.roundedBorder)
                                    .accessibilityIdentifier("login.confirmPassword")
                            }
                        }

                        // 服务器地址入口：默认折叠，连接失败或真机默认 localhost 时高亮提示。
                        serverAddressSection

                        if let error {
                            ErrorBanner(message: error)
                                .accessibilityIdentifier("login.error")
                        }

                        Button {
                            Task { await submit() }
                        } label: {
                            HStack {
                                if state == .busy { ProgressView().tint(.white) }
                                Text(buttonTitle)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(state == .busy || !formValid)
                        .accessibilityIdentifier(mode == .login ? "login.submit" : "register.submit")
                    }

                    Button {
                        switchMode()
                    } label: {
                        Text(mode == .login ? "没有账号？立即注册" : "已有账号？去登录")
                            .font(.subheadline)
                    }
                    .accessibilityIdentifier("login.switchMode")
                }
                .padding()
            }
            .navigationTitle("我的简历")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showServerSettings.toggle()
                    } label: {
                        Image(systemName: "server.rack")
                    }
                    .accessibilityLabel("服务器设置")
                    .accessibilityIdentifier("login.serverToggle")
                }
            }
        }
    }

    /// 可折叠的服务器地址区块。真机连不上时立即可改，解开「进不去设置页」的死锁。
    private var serverAddressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation { showServerSettings.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showServerSettings ? "chevron.down" : "chevron.right")
                    Text("服务器地址")
                    Spacer()
                    Text(AppConfig.baseURL)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .font(.subheadline)
            }
            .foregroundStyle(.primary)
            .accessibilityIdentifier("login.serverDisclosure")

            if AppConfig.isLocalhostDefault && state != .busy {
                Text("真机使用时请把 localhost 改成电脑的局域网 IP（如 http://192.168.1.10:3000）或线上域名，否则连不上服务器。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if showServerSettings {
                Field("接口地址") {
                    TextField("http://192.168.1.10:3000", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("login.serverURL")
                }
                Text("填写后端服务根地址，不含 /api 与结尾斜杠。局域网地址需手机与电脑同网络；线上填 https 域名。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("保存地址") {
                    AppConfig.baseURL = serverURL
                    error = nil
                    withAnimation { showServerSettings = false }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!AppConfig.isValidBaseURL(serverURL))
                .accessibilityIdentifier("login.serverSave")
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var buttonTitle: String {
        if state == .busy { return mode == .login ? "登录中…" : "注册中…" }
        return mode == .login ? "登录" : "注册"
    }

    private var formValid: Bool {
        let nameOK = mode == .login ? !username.isEmpty : username.count >= 3
        let pwdOK = mode == .login ? !password.isEmpty : password.count >= 6
        let confirmOK = mode == .login || password == confirmPassword
        return nameOK && pwdOK && confirmOK
    }

    private func switchMode() {
        mode = (mode == .login) ? .register : .login
        error = nil
        if mode == .register { username = "" }
        else { username = "admin" }
        password = ""
        confirmPassword = ""
    }

    private func submit() async {
        state = .busy
        error = nil
        // 提交前把编辑过的地址落库，避免用户改了地址却没点「保存地址」。
        if AppConfig.isValidBaseURL(serverURL) && serverURL != AppConfig.baseURL {
            AppConfig.baseURL = serverURL
        }
        do {
            if mode == .login {
                try await appState.login(username: username, password: password)
            } else {
                try await appState.register(username: username, password: password)
            }
            // 登录成功后 currentUser 有值，RootView 自动切到主导航。
        } catch {
            // 连接类错误附上当前服务端地址，否则用户只看到「无法连接服务器」无从下手。
            if let api = error as? APIError, api.status == -1 {
                self.error = "\(api.message)\n当前服务端：\(AppConfig.baseURL)。请点上方「服务器地址」检查。\(AppConfig.isLocalhostDefault ? "真机不能用 localhost。" : "")"
            } else {
                self.error = errorMessage(error)
            }
        }
        state = .idle
    }
}

enum AuthMode {
    case login, register
}
