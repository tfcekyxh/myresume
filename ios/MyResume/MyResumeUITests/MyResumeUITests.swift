import XCTest

/// iOS 端到端（UI）测试：用内存 Mock API 拦截 /api/*，不依赖真实后端。
///
/// 通过 launchEnvironment 注入：
/// - `MYRESUME_MOCK_API=1`：启用 MockAPIURLProtocol（仅 DEBUG 构建存在）
/// - `MYRESUME_E2E_SCENARIO=seeded|empty`：预置「已登录+有数据」或「空」状态
///
/// 覆盖 Web 版 e2e 的核心流程：认证、列表、草稿自动保存、版本、设置。
final class MyResumeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["MYRESUME_MOCK_API"] = "1"
        app.launchEnvironment["MYRESUME_E2E_SCENARIO"] = "empty"
        // 清掉 UserDefaults 里可能残留的「最近编辑简历」与服务端地址，保证用例隔离。
        app.launchEnvironment["MYRESUME_BASE_URL"] = "http://mock.local"
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: - Helper

    private func launch(scenario: String = "empty") {
        app.launchEnvironment["MYRESUME_E2E_SCENARIO"] = scenario
        app.launch()
    }

    private func login(username: String = "e2e-tester", password: String = "test1234") {
        let userField = app.textFields["login.username"]
        XCTAssertTrue(userField.waitForExistence(timeout: 10), "应显示登录页")
        userField.tap()
        userField.typeText(username)
        let pwdField = app.secureTextFields["login.password"]
        pwdField.tap()
        pwdField.typeText(password)
        app.buttons["login.submit"].tap()
        XCTAssertTrue(app.buttons["resume.create"].waitForExistence(timeout: 10), "登录后应进列表页")
    }

    private func createResume(named title: String) {
        app.buttons["resume.create"].tap()
        let field = app.textFields["dialog.title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(title)
        app.buttons["dialog.confirm"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 8), "新建后列表应出现该简历")
    }

    // MARK: - 登录 / 注册（含 bug 回归）

    /// 回归：真机上默认 localhost 连不上，登录页必须能直接改服务端地址，
    /// 且连接失败时要把当前地址显示在错误里，而不是让用户对着「无法连接服务器」发呆。
    func testServerAddressIsEditableOnLogin() {
        launch()
        XCTAssertTrue(app.buttons["login.serverDisclosure"].waitForExistence(timeout: 10))

        app.buttons["login.serverDisclosure"].tap()
        let urlField = app.textFields["login.serverURL"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText("http://192.168.1.10:3000")
        XCTAssertTrue(app.buttons["login.serverSave"].isEnabled)
        app.buttons["login.serverSave"].tap()

        XCTAssertFalse(urlField.exists, "保存后地址区块应收起")
        XCTAssertTrue(app.staticTexts["http://192.168.1.10:3000"].waitForExistence(timeout: 5),
                      "折叠行应展示刚保存的地址")
    }

    func testInvalidServerAddressIsRejected() {
        launch()
        app.buttons["login.serverDisclosure"].tap()
        let urlField = app.textFields["login.serverURL"]
        XCTAssertTrue(urlField.waitForExistence(timeout: 5))
        urlField.tap()
        urlField.typeText("not-a-url")
        XCTAssertFalse(app.buttons["login.serverSave"].isEnabled, "非法地址不应允许保存")
    }

    func testLoginFailureShowsCurrentServerAddress() {
        // 关掉 mock，让请求真的失败（指向不可达地址）
        app.launchEnvironment["MYRESUME_MOCK_API"] = "0"
        app.launchEnvironment["MYRESUME_BASE_URL"] = "http://127.0.0.1:1"
        app.launch()
        let pwd = app.secureTextFields["login.password"]
        XCTAssertTrue(pwd.waitForExistence(timeout: 10))
        app.buttons["login.submit"].tap()

        let error = app.staticTexts["login.error"]
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertTrue(error.label.contains("127.0.0.1:1"), "错误文案必须带上当前服务端地址")
    }

    func testSwitchBetweenLoginAndRegister() {
        launch()
        XCTAssertTrue(app.buttons["login.switchMode"].waitForExistence(timeout: 10))
        app.buttons["login.switchMode"].tap()
        XCTAssertTrue(app.secureTextFields["login.confirmPassword"].waitForExistence(timeout: 5),
                      "注册模式应显示确认密码")
        XCTAssertTrue(app.buttons["register.submit"].exists)

        app.buttons["login.switchMode"].tap()
        XCTAssertFalse(app.secureTextFields["login.confirmPassword"].exists, "登录模式不该显示确认密码")
    }

    func testRegisterRequiresMatchingPasswords() {
        launch()
        app.buttons["login.switchMode"].tap()
        let userField = app.textFields["login.username"]
        userField.tap()
        userField.typeText("newuser")
        app.secureTextFields["login.password"].tap()
        app.secureTextFields["login.password"].typeText("password1")
        app.secureTextFields["login.confirmPassword"].tap()
        app.secureTextFields["login.confirmPassword"].typeText("password2")
        XCTAssertFalse(app.buttons["register.submit"].isEnabled, "两次密码不一致应禁用注册")
    }

    func testLoginSuccess() {
        launch()
        login()
    }

    // MARK: - 简历列表

    func testCreateResume() {
        launch()
        login()
        createResume(named: "前端简历")
    }

    func testSeededResumeShowsInList() {
        launch(scenario: "seeded")
        // seeded 场景：启动即已登录，直接看到列表和预置简历
        XCTAssertTrue(app.buttons["resume.create"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["测试简历"].exists)
    }

    func testRenameResume() {
        launch(scenario: "seeded")
        XCTAssertTrue(app.buttons["resume.menu.r-e2e-1"].waitForExistence(timeout: 10))
        app.buttons["resume.menu.r-e2e-1"].tap()
        app.buttons["重命名"].tap()
        let field = app.textFields["dialog.title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("-改名")
        app.buttons["dialog.confirm"].tap()
        XCTAssertTrue(app.staticTexts["测试简历-改名"].waitForExistence(timeout: 8))
    }

    func testDeleteResumeNeedsConfirmation() {
        launch(scenario: "seeded")
        app.buttons["resume.menu.r-e2e-1"].tap()
        app.buttons["resume.menu.delete"].tap()
        XCTAssertTrue(app.buttons["确认删除"].waitForExistence(timeout: 5))
        app.buttons["确认删除"].tap()
        XCTAssertFalse(app.staticTexts["测试简历"].waitForExistence(timeout: 5))
    }

    // MARK: - 编辑页 / 草稿

    func testEditFormAndAutosave() {
        launch(scenario: "seeded")
        app.buttons["resume.row.r-e2e-1"].tap()
        XCTAssertTrue(app.buttons["edit.toolbar.存档"].waitForExistence(timeout: 10))

        let nameField = app.textFields["form.basic.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("- edited")
        // 防抖 1s + 保存状态文案
        XCTAssertTrue(app.staticTexts["edit.saveStatus"].waitForExistence(timeout: 8))
    }

    func testAddEducationItem() {
        launch(scenario: "seeded")
        app.buttons["resume.row.r-e2e-1"].tap()
        let add = app.buttons["form.add.添加教育经历"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        add.tap()
        // 两次添加应出现两条（删除按钮文案按条目计）
        let deleteButtons = app.buttons.matching(NSPredicate(format: "label == %@", "删除"))
        XCTAssertEqual(deleteButtons.count, 3) // 1 条预置 + 2 条新增
    }

    // MARK: - 版本

    func testVersionArchiveAndList() {
        launch(scenario: "seeded")
        app.buttons["resume.row.r-e2e-1"].tap()
        app.buttons["edit.toolbar.存档"].tap()
        let noteField = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "如：投递前端岗的版本")).firstMatch
        if noteField.exists {
            noteField.tap()
            noteField.typeText("e2e 存档")
        }
        app.buttons["确认存档"].tap()
        // 切到版本 tab
        app.buttons["已归档的简历版本"].tap()
        XCTAssertTrue(app.buttons["versions.viewDraft"].waitForExistence(timeout: 8))
    }

    // MARK: - 设置

    func testSettingsReachableAndShowsServerURL() {
        launch(scenario: "seeded")
        app.buttons["root.settings"].tap()
        XCTAssertTrue(app.textFields["login.serverURL"].waitForExistence(timeout: 5),
                      "设置页应展示可编辑的服务端地址")
    }
}
