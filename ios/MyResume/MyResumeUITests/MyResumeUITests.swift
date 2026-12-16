import XCTest

/// iOS 端到端（UI）测试：本地版直接操作真实 App（数据存本机 SQLite，无网络、无登录）。
/// 每个用例用独立的 App 沙盒，启动即进入简历列表；需要数据时通过 UI 新建，
/// 保证用例之间互不依赖。
final class MyResumeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() {
        app?.terminate()
        super.tearDown()
    }

    // MARK: - Helper

    private func launch() {
        app.launch()
    }

    /// 通过 UI 新建一份简历并进入编辑页。
    @discardableResult
    private func createResume(named title: String) -> Void {
        XCTAssertTrue(app.buttons["resume.create"].waitForExistence(timeout: 10))
        app.buttons["resume.create"].tap()
        let field = app.textFields["dialog.title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(title)
        app.buttons["dialog.confirm"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 8), "新建后列表应出现该简历")
    }

    /// 新建简历并进入其编辑页。
    private func openNewResumeForEdit(named title: String = "测试简历") {
        createResume(named: title)
        // 新建后自动 push 到编辑页
        XCTAssertTrue(app.buttons["edit.toolbar.存档"].waitForExistence(timeout: 10))
    }

    // MARK: - 启动 / 列表

    /// 本地版不需要登录：启动即进列表页。
    func testLaunchDirectlyIntoListWithoutLogin() {
        launch()
        XCTAssertTrue(app.buttons["resume.create"].waitForExistence(timeout: 10),
                      "本地版启动应直接进入简历列表，且不出现登录页")
        XCTAssertFalse(app.secureTextFields["login.password"].exists, "不应出现登录页")
    }

    func testCreateResume() {
        launch()
        createResume(named: "前端简历")
    }

    func testRenameResume() {
        launch()
        createResume(named: "测试简历")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "resume.menu.")).firstMatch.tap()
        app.buttons["重命名"].tap()
        let field = app.textFields["dialog.title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("-改名")
        app.buttons["dialog.confirm"].tap()
        XCTAssertTrue(app.staticTexts["测试简历-改名"].waitForExistence(timeout: 8))
    }

    func testDeleteResumeNeedsConfirmation() {
        launch()
        createResume(named: "测试简历")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "resume.menu.")).firstMatch.tap()
        app.buttons["resume.menu.delete"].tap()
        XCTAssertTrue(app.buttons["确认删除"].waitForExistence(timeout: 5))
        app.buttons["确认删除"].tap()
        XCTAssertFalse(app.staticTexts["测试简历"].waitForExistence(timeout: 5))
    }

    // MARK: - 编辑 / 草稿

    func testEditFormAndAutosave() {
        launch()
        openNewResumeForEdit()
        let nameField = app.textFields["form.basic.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("张三")
        // 防抖 1s 后应显示已保存状态
        XCTAssertTrue(app.staticTexts["edit.saveStatus"].waitForExistence(timeout: 8))
    }

    func testAddEducationItem() {
        launch()
        openNewResumeForEdit()
        let add = app.buttons["form.add.添加教育经历"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        add.tap()
        let deleteButtons = app.buttons.matching(NSPredicate(format: "label == %@", "删除"))
        XCTAssertEqual(deleteButtons.count, 2)
    }

    // MARK: - 版本

    func testVersionArchiveAndList() {
        launch()
        openNewResumeForEdit()
        app.buttons["edit.toolbar.存档"].tap()
        let noteField = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "如：投递前端岗的版本")).firstMatch
        if noteField.exists {
            noteField.tap()
            noteField.typeText("e2e 存档")
        }
        app.buttons["确认存档"].tap()
        app.buttons["已归档的简历版本"].tap()
        XCTAssertTrue(app.buttons["versions.viewDraft"].waitForExistence(timeout: 8))
    }

    // MARK: - 设置 / 备份

    func testSettingsReachable() {
        launch()
        XCTAssertTrue(app.buttons["root.settings"].waitForExistence(timeout: 10))
        app.buttons["root.settings"].tap()
        XCTAssertTrue(app.buttons["数据备份与迁移"].waitForExistence(timeout: 5),
                      "设置页应提供本地数据备份入口")
    }
}
