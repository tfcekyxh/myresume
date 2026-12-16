# iOS 原生版（SwiftUI）

这是简历 Web 应用的 iOS 原生实现，位于独立分支 `ios-native-app`，不改动原有 Web 工程。

## 架构决策：为什么 App 是「客户端」而不是把后端搬进手机

Web 后端是 Express 5 + Bun + SQLite 的单实例服务，部署在 Railway，承担鉴权会话、限流、
SQLite 存储、docx/PDF 生成、大模型解析、邮件发送。这些能力**无法也不应该塞进 iOS 沙盒**：

- `bun:sqlite`、`Bun.password`、express-session 都是 Bun/Node 服务端运行时能力，iOS 没有；
- 会话、限流计数、证件照、版本快照需要跨设备持久且集中管理，放在手机本地会与 Web 端数据分叉；
- 大模型 Key、邮件 API Key 只能留在服务端，打包进 App 会被逆向。

因此 iOS 版是**原生客户端，连接现有后端 API**。数据契约、接口路径、交互流程与 Web 版完全一致，
后端一行代码都不用改。这样「核心功能与体验一致」是设计上的必然，而不是近似。

## 工程结构

```
ios/MyResume/
  MyResume.xcodeproj/project.pbxproj   Xcode 工程（iOS 16 部署目标）
  MyResume/
    MyResumeApp.swift          @main 入口，启动时恢复会话
    Models/
      ResumeModels.swift       简历数据模型（与 shared/resume-schema.ts 对齐）
      APIModels.swift          接口 DTO
    Networking/
      APIClient.swift          URLSession 封装、cookie 会话、二进制上传下载
      AppConfig.swift          服务端地址 / 最近编辑简历（UserDefaults）
    Services/APIServices.swift 语义化接口（auth/resume/version/photo/import/export/backup）
    State/
      AppState.swift           全局登录态
      DraftViewModel.swift     草稿加载 + 1s 防抖自动保存 + 后台 flush
    Utils/
      iOSBridges.swift         照片压缩、docx/pdf 文本提取、文件分享/选择、照片选择
      FontDetector.swift       docx 字体探测（纯逻辑）
      DateFormatting.swift     时间格式化
    Views/                     全部页面（见下）
    Assets.xcassets/           图标、强调色、启动背景色
    Info.plist                 屏幕方向、ATS 局域网例外
```

### 页面与导航对照

| Web 路由 | iOS 视图 | 说明 |
| --- | --- | --- |
| `/login` | `LoginView` | 登录/注册切换、用户名预填 admin、密码二次校验 |
| `/resumes` | `ResumeListView` | 列表、新建/重命名/删除、管理员入口、登出 |
| `/resumes/:id/edit` | `EditResumeView` + `ResumeFormView` | 7 模块表单、草稿自动保存、导入/存档/导出 |
| `/resumes/:id/versions` | `VersionsView` | 草稿条目 + 历史版本查看/恢复/删除/发邮箱 |
| `/admin` | `AdminBackupView` | 整库导出/导入 |
| （新增） | `SettingsView` | 配置服务端地址——原生版必需 |

导航用 `NavigationStack` + `navigationDestination`（iOS 16）；编辑/版本切换用分段控件，
等价 Web 的 `ResumeTabs`。

## 编译与运行

需要 **Xcode 15 或更高**（包含 iOS 17+ SDK 即可向后兼容 iOS 16 部署目标）。

1. 用 Xcode 打开 `ios/MyResume/MyResume.xcodeproj`。
2. 选中 `MyResume` target → Signing & Capabilities 里选择自己的 Team（改 Bundle ID 可选）。
3. 选择 iOS 16.0+ 的模拟器或真机，Command+R 运行。
4. 首次启动在「设置」（列表页右上角齿轮）里把服务端地址改成：
   - 模拟器连本机后端：`http://localhost:3000`（默认值，无需改）；
   - 真机连电脑后端：`http://<电脑局域网IP>:3000`，电脑与手机需同网络；
   - 线上：`https://<你的 Railway 域名>`。

> 本机（本仓库开发环境）只安装了 Swift 命令行工具，没有完整 Xcode / iOS SDK / 模拟器，
> 因此**无法在这里执行真正的 `xcodebuild` 编译**。已完成的是：全部 Swift 文件语法解析通过；
> 模型/网络/服务/状态等 Foundation 层通过 `swiftc -typecheck` 完整类型检查；
> `project.pbxproj` 通过括号平衡、ID 唯一性与引用完整性校验。请在有 Xcode 的机器上按上面步骤编译。

## 无法直接迁移的部分与替代方案

| Web 能力 | 原生版处理 | 原因 / 替代方案 |
| --- | --- | --- |
| 同源相对路径 `/api` | `AppConfig.baseURL` + 设置页 | App 不是浏览器、没有「同源」概念，必须显式配置绝对地址 |
| Cookie 会话（httpOnly, 30 天） | `URLSession` 共享 `HTTPCookieStorage` | 行为等价浏览器 cookie jar，自动持久化并携带，无需改后端 |
| CSRF Origin 校验 | 天然不受影响 | 原生请求不带 Origin；服务端 csrf.ts 对「无 Origin」放行，正是为非浏览器客户端设计 |
| `<a download>` 浏览器下载 | `UIActivityViewController` 分享到「文件」 | iOS 无浏览器下载栏，用系统分享面板保存 docx/pdf/sqlite |
| `<input type=file>` | `UIDocumentPickerViewController` | 选 .txt/.md/.docx/.pdf/.sqlite |
| 拖拽排序（dnd-kit） | 保留增删，暂不做拖拽排序 | SwiftUI 的 `onMove` 需要 List + EditMode，与当前卡片式表单布局冲突；条目顺序在导出时仍固定按数组顺序。如需拖拽，后续可在 List 容器里补 `onMove` |
| 草稿 `visibilitychange`/`pagehide` keepalive flush | `scenePhase` 进入后台时 flush | iOS 无页面生命周期事件，用 `scenePhase` 等价触发；均调用同一 PATCH 草稿接口 |
| canvas 测宽探测字体 | `UIFont.familyNames` 匹配候选清单 | iOS 无 canvas；探测结果同样传给后端用于 docx 字体 |
| mammoth 解析 docx 文本 | 系统 `Compression` 解压 + `XMLParser` 提取 `w:t` | 无 JS 库；用系统能力提取纯文本，零第三方依赖 |
| pdfjs 解析 PDF 文本 | 系统 `PDFKit` 逐页取 `page.string` | 系统框架等价能力；扫描件同样不支持，给出相同提示 |
| `localStorage` 记住最近简历 | `UserDefaults`（按用户名分键） | 语义一致 |
| 浏览器响应式布局 | SwiftUI 自适应 + safeArea | 原生布局天然适配各尺寸；同样支持深色模式 |
| 服务端生成 docx/PDF | 仍由服务端生成 | 后端 PDFKit + 字体子集化在 iOS 无等价物，保持服务端生成最可靠 |

### 已知限制

- **草稿保存时机**：Web 端用 `fetch(keepalive)` 在页面卸载时补发；iOS 在 `scenePhase` 变为
  `.background`/`.inactive` 时 flush，属等价但未逐字节相同的实现。极端情况（进程被系统强杀）
  仍依赖 1 秒防抖窗口内已发出的请求。
- **文件文字提取**：docx 的极简 ZIP 读取只处理 `PK\x03\x04` 本地头且无数据描述符的常见情况；
  极少数非标准 docx（分卷/特殊压缩）可能提取失败，此时提示改用粘贴文本。PDF 扫描件无文本层，
  与 Web 版一致不支持 OCR。
- **拖拽排序**：见上表，首版未实现列表内拖拽改变条目顺序。

## 编译验证

### GitHub Actions（`.github/workflows/ios-build.yml`）

推送到 `ios-native-app` 会触发两个任务，产物都在该次运行的 Artifacts 区下载：

- **Swift 静态验证 + 工程包 (Linux, ubuntu-24.04)**：安装 Swift 6.0 后做全量语法解析、
  Foundation 层类型检查、pbxproj 结构校验（免费账号即可跑通，当前为 **成功**）。
  产物 `MyResume-iOS-工程包`：完整 Xcode 工程源码 zip，任何账号都能拿到。
- **Xcode 编译导出 .ipa (macOS)**：在 macOS runner 上用 `xcodebuild` 以 iOS 16 部署目标、
  iphoneos SDK 编译，再按标准结构（`Payload/MyResume.app`）打成 **.ipa**。
  产物 `MyResume-ipa` 与编译日志 `xcode-build-log`。
  - 工程已补共享 scheme `MyResume.xcscheme`（archive/build 需要 scheme，原先只有 target）。
  - 用 `CODE_SIGNING_ALLOWED=NO` 免签名编译。这样产出的 ipa **未签名**，无法直接安装到未越狱真机；
    要真机可安装，需在有 Apple 开发者账号的环境里改成 ad-hoc / development 签名后重新 exportArchive。
    workflow 里已备好 `ExportOptions.plist`（ad-hoc），有付费团队时把编译步骤换成
    `xcodebuild archive` + `xcodebuild -exportArchive` 即可产出签名 ipa。
  > 限制：本仓库账号的 GitHub Actions 无 macOS runner 额度（arm64 报 `not supported`，
  > Intel `macos-13` 排队后因容量不足被取消），因此该任务在当前账号无法完成、不会产出 ipa。
  > 这是平台额度问题，不是工程问题；在有 macOS 分钟数的账号/付费计划上会正常产出 ipa。
  > 本地要出 ipa：用 Xcode 15+ 打开工程，Archive 后按 ad-hoc/development 导出。

CI 过程中修正的两个跨平台问题已固化进代码：
- `APIClient.swift` 条件导入 `FoundationNetworking`（Linux 上 URLSession 在该模块，iOS 上在 Foundation）。
- Linux 工具链无 SwiftUI 模块，类型检查范围限定为纯 Foundation 层；UI 层由 Xcode 任务覆盖。

### 本地静态检查记录

- `swiftc -parse`：26 个 Swift 文件全部通过。
- `swiftc -typecheck`：Foundation / 网络 / 服务 / 状态层全部通过。
- `project.pbxproj`：括号平衡、ID 全部有定义、磁盘上 26 个 Swift 文件与资源全部被引用。
