import SwiftUI

/// 登录 / 注册页，对应 Web 的 LoginPage。
/// 保留原体验：登录页用户名预填 admin；两种模式切换；密码二次确认。
struct LoginView: View {
    @EnvironmentObject var appState: AppState
    @State private var mode: AuthMode = .login
    @State private var username = "admin"
    @State private var password = ""
    @State private var confirmPassword = ""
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
                        }

                        Field("密码") {
                            SecureField("密码", text: $password)
                                .textFieldStyle(.roundedBorder)
                        }

                        if mode == .register {
                            Field("确认密码") {
                                SecureField("确认密码", text: $confirmPassword)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }

                        if let error {
                            ErrorBanner(message: error)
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
                    }

                    Button {
                        switchMode()
                    } label: {
                        Text(mode == .login ? "没有账号？立即注册" : "已有账号？去登录")
                            .font(.subheadline)
                    }
                }
                .padding()
            }
            .navigationTitle("我的简历")
        }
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
        do {
            if mode == .login {
                try await appState.login(username: username, password: password)
            } else {
                try await appState.register(username: username, password: password)
            }
            // 登录成功后 currentUser 有值，RootView 自动切到主导航。
        } catch {
            self.error = errorMessage(error)
        }
        state = .idle
    }
}

enum AuthMode {
    case login, register
}
