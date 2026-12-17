# iOS 原生版（SwiftUI，纯本地单机）

这是简历应用的 iOS 原生实现，位于独立分支 `ios-native-app`，不改动原有 Web 工程。

## 架构决策：纯本地，不需要服务器

**iOS 版是完整的本地单机应用**：所有数据存在 App 沙盒的 SQLite 文件里，
无登录、无账号、无网络请求，导出与导入全部在设备本地完成。App 不连接 Web 后端，
Web 端与 iOS 端的数据互不影响（通过备份文件手动迁移）。

这样做的取舍：
- 好处：离线可用、启动即用、无"连不上服务器"问题、无需部署后端、无 API Key 泄露风险。
- 代价：与 Web 端数据不实时互通；没有多用户/邮件发送/AI 结构化解析能力。

原来的网络客户端架构（APIClient / MockAPI / LoginView）已移除；服务层的 enum 名与方法签名保留，
内部改成调用本地存储与导出模块，视图层几乎未动。

## 工程结构

```
ios/MyResume/
  MyResume.xcodeproj/project.pbxproj   Xcode 工程（iOS 16 部署目标）
  MyResume/
    MyResumeApp.swift          @main 入口，直接进主界面
    Models/
      ResumeModels.swift       简历数据模型（与 shared/resume-schema.ts 对齐）
      APIModels.swift          数据 DTO（沿用旧名）
    Networking/
      AppConfig.swift          最近编辑简历（UserDefaults）
    Storage/                   ★ 本地化核心
      LocalDatabase.swift      SQLite3 封装：resumes + resume_versions 两表，Documents/myresume.sqlite3
      ZipWriter.swift          纯 Foundation ZIP 写入（stored），用于 docx / 备份
      EmbeddedFont.swift       从 bundle 注册内嵌 NotoSansSC（Regular/Bold）到 CoreText
      LocalDocxExporter.swift  手写 OOXML 生成 docx（现代简约黑白灰样式，见下）
      LocalPdfExporter.swift   CoreGraphics + CoreText 生成 PDF（同款样式，内嵌字体）
      LocalResumeParser.swift  文本 → ResumeData 的本地规则解析（替代 AI）
    Fonts/
      NotoSansSC-Regular.ttf   内嵌中文字体（10MB，与 server/assets/fonts 同一份）
      NotoSansSC-Bold.ttf      内嵌中文字体粗体（10MB）
    Services/APIServices.swift 语义化接口，内部走本地存储/导出/备份
    State/
      AppState.swift           固定本地用户（免登录）
      DraftViewModel.swift     草稿加载 + 1s 防抖自动保存 + 后台 flush
    Utils/
      iOSBridges.swift         照片压缩、docx/pdf 文本提取、文件分享/选择、照片选择
      FontDetector.swift       docx 字体探测（纯逻辑）
      DateFormatting.swift     时间格式化
    Views/                     全部页面（见下）
    Assets.xcassets/           图标、强调色
    Info.plist                 屏幕方向等
```

**工程由 `ios/generate_pbxproj.py` 生成**：增删 Swift 文件后改 `FILES` 列表并重跑该脚本，
然后**必须执行 `plutil -lint MyResume.xcodeproj/project.pbxproj`** 校验语法
（曾因 `OTHER_LDFLAGS` 少写括号导致 Xcode 无法打开工程，plutil 能提前发现）。
SQLite3 通过 target 的 `OTHER_LDFLAGS = ("$(inherited)", "-lsqlite3")` 链接，零第三方依赖。

### 页面与导航对照

| 页面 | iOS 视图 | 说明 |
| --- | --- | --- |
| （无登录） | `RootView` → `MainNavigationView` | 启动直接进列表，无登录/注册页 |
| `/resumes` | `ResumeListView` | 列表、新建/重命名/删除 |
| `/resumes/:id/edit` | `EditResumeView` + `ResumeFormView` | 7 模块表单、草稿自动保存、导入/存档/导出 docx/PDF |
| `/resumes/:id/versions` | `VersionsView` | 草稿条目 + 历史版本查看/恢复/删除/导出 Word |
| `/admin` | `AdminBackupView` | 整库 JSON 导出/导入 |
| 设置 | `SettingsView` | 数据备份入口、清空数据、关于 |

导航用 `NavigationStack` + `navigationDestination`（iOS 16）；编辑/版本切换用分段控件。

## 编译与运行

需要 **Xcode 15 或更高**（iOS 17+ SDK 可向后兼容 iOS 16 部署目标）。

1. 用 Xcode 打开 `ios/MyResume/MyResume.xcodeproj`。
2. 选中 `MyResume` target → Signing & Capabilities 里选择自己的 Team（改 Bundle ID 可选）。
3. 选择 iOS 16.0+ 模拟器或真机，Command+R 运行。
4. 启动即见简历列表，无需登录、无需配置任何地址。

> 本机（开发容器）只有 Swift 命令行工具，无完整 Xcode / iOS SDK / 模拟器，
> 真编译靠 GitHub Actions（见下）。本地可做：`swiftc -parse` 全量语法检查、
> Foundation 模型/工具层的 `swiftc -typecheck`、`plutil -lint` 工程校验。

## 本地化后的能力对照

| Web 能力 | 本地版处理 |
| --- | --- |
| 登录 / 多用户 | 取消，单用户免登录，所有数据在本机 |
| SQLite 存储 | `LocalDatabase`（系统 SQLite3），Documents/myresume.sqlite3 |
| 草稿自动保存 | 1s 防抖整体覆盖本地记录；`scenePhase` 进后台时 flush |
| 版本存档/恢复 | 本地 `resume_versions` 表，只读快照 |
| 证件照 | 压缩后 base64 存本地，导出 docx 时嵌入 |
| 服务端生成 docx | 本地手写 OOXML（`LocalDocxExporter`），现代简约样式：黑/灰配色、章节标题黑色粗体+浅灰下边框、姓名深黑 24pt、制表位多栏+时间右对齐、每模块独立编号 |
| 服务端生成 PDF | 本地 CoreGraphics + CoreText 绘制（`LocalPdfExporter`），同款现代简约样式：纯黑白灰、靠粗体/正常体与灰度做强弱、章节标题横线紧贴文字、时间右对齐；用内嵌 NotoSansSC 字体，任何设备观感一致 |
| AI 结构化解析导入 | 本地规则解析（`LocalResumeParser`），识别联系方式/章节/要点，识别不到的字段留空由用户补 |
| 浏览器下载 | `UIActivityViewController` 分享到「文件」App |
| 文件选择 | `UIDocumentPickerViewController`（.txt/.md/.docx/.pdf/.json） |
| 整库备份 | 全量 JSON 导出/导入（替代原来的 .sqlite 文件） |
| 邮件发送 | 取消，改为导出 Word 文件由用户自行发送 |

### 导出样式（用户选定）

导出采用「现代简约」风格（用户在 3 套样例中选定，不要彩色）：
- **纯黑白灰，不用任何彩色**；靠**字重**（粗体/正常体）与**灰度深浅**做强弱区分。
- 姓名：近黑粗体；条目标题（公司/学校/项目名）：黑色粗体。
- **章节标题（教育/技能/工作/项目经历）**：**黑底白字粗体标签**——黑底只盖住标题那几个字（左右各 5pt padding，
  **不通栏**），白字用粗体；标签下方一条浅灰横线紧贴标签底。黑底高度按字体 ascent/descent 精确计算，
  白字底部到横线只留 2pt，不再有松垮空隙。
- 正文 / 要点：深灰正常体；时间 / 联系方式 / 编号：中灰正常体。
- PDF 与 Word 两端样式保持一致。改样式时两个 Exporter 要一起改。

### 已知限制

- **规则导入不如 AI**：`LocalResumeParser` 用启发式规则，复杂版式的简历可能字段识别不全，需手动补全。
- **IPA 体积**：因内嵌 NotoSansSC Regular/Bold 共 20MB，IPA 约 12MB（此前约 327KB）。这是换取
  「导出 PDF 在任何设备都与 Web 版观感一致」的代价。
- **docx 字体**：与后端行为一致——字体名写进 OOXML 由 Word 匹配本机字体，未安装时由 Word 回退；
  PDF 则因字体已内嵌而不受此影响。
- **docx 照片**：用 stored 方式打包 ZIP，Word 可正常打开；照片以 JPEG 嵌入。
- **文件文字提取**：docx 的极简 ZIP 读取只处理常见结构；PDF 扫描件无文本层，不支持 OCR。
- **拖拽排序**：首版未实现列表内拖拽改变条目顺序。
- **数据不跨设备**：与 Web 端不互通，换机靠备份 JSON 手动迁移。

## E2E UI 测试（`ios/scripts/run-uitests.sh`）

`MyResumeUITests` target，10 个 XCTest 用例覆盖：启动免登录直达列表、新建/重命名/删除简历、
编辑表单与草稿自动保存、添加条目、版本存档、设置页。本地版无需 Mock API——测试直接操作
真实 App，每个用例用独立沙盒，需要数据时通过 UI 新建。

- **CI**：`uitest` job 用 `xcodebuild build-for-testing` 验证全部用例能编译通过
  （云端 Intel 模拟器执行 XCUITest 会卡住，故只编译不执行）。
- **本地执行全部用例**：`bash ios/scripts/run-uitests.sh`（需 Xcode 15+ 与 iPhone 模拟器，
  可用 `DEST` 环境变量指定），报告在 `build/MyResumeUI.xcresult`。
- 定位元素统一用 `accessibilityIdentifier`（`resume.*` / `edit.*` / `form.*` / `versions.*`），
  新增交互控件时请一并加上。

## 编译验证

### GitHub Actions（`.github/workflows/ios-build.yml`）

推送到 `ios-native-app` 触发三个任务，产物在 Artifacts 区与 Release 下载。
方案参考同账号 `wordbook-app` 的 `.github/workflows/ios-sidestore.yml`。

- **Swift 静态验证 + 工程包 (Linux, ubuntu-24.04)**：Swift 6.0 全量语法解析、
  Foundation 模型/工具层类型检查、pbxproj 结构校验。产物 `MyResume-iOS-工程包`。
- **UI 测试编译验证 (macOS, `macos-15-intel`)**：`xcodebuild build-for-testing` 编译全部 E2E 用例。
- **构建未签名 IPA (macOS, `macos-15-intel`)**：`ios/scripts/build-ios-ipa.sh` 用 `xcodebuild archive`
  以 iOS 16 部署目标产出未签名 device 构建，打成标准 `Payload/MyResume.app` 结构的 **.ipa**，
  随附 `.sha256`。产物 `MyResume-sidestore-ipa`（Artifact）+ Release `ios-sidestore-latest`。
  - 产出的是**未签名 IPA**：用 **SideStore** 可在设备上用你自己的 Apple ID 重签名安装。
  - `macos-15-intel` 是本账号唯一能稳定分配到 runner 的 label（`macos-14`/`latest`/`13` 会报不支持或排队取消）。

**当前状态：三个 job 全绿**（Xcode 16.4 / iPhoneOS18.5 SDK 真编译通过，IPA 约 12 MB（含内嵌中文字体））。

下载 IPA：[Releases 页](https://github.com/tfcekyxh/myresume/releases/tag/ios-sidestore-latest)
（`MyResume-SideStore.ipa` + `.sha256`），或对应运行的 Artifacts 区 `MyResume-sidestore-ipa`。

### 本地静态检查记录

- `swiftc -parse`：30 个 Swift 文件全部通过。
- `swiftc -typecheck`：Foundation 模型/工具/解析器、SQLite 存储层、导出器、服务层全部通过（本地 macOS SDK）。
- `plutil -lint project.pbxproj`：OK。
- docx 产物实测：ZIP 合法、内部 XML 全部可解析；PDF 产物实测：`file` 识别为 PDF 1.3。

## 从网络版迁移到本地版（给未来的维护者）

服务层 `APIServices.swift` 的 enum 名与方法签名刻意保持不变，视图层无需改网络相关调用。
要改本地行为，只需动 `Storage/` 下的模块。数据源唯一可信的是 `LocalDatabase.swift` 的两张表。
新增 Swift 文件后记得改 `generate_pbxproj.py` 的 `FILES` 并重跑生成 + `plutil -lint`。
