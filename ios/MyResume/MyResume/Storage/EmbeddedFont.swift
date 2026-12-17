import Foundation
import CoreGraphics
import CoreText

/// 内嵌中文字体管理：App bundle 里打包了 NotoSansSC Regular/Bold（共 20MB），
/// 与 Web 后端 server/assets/fonts 的是同一份，保证导出的 PDF 在任何设备（含没装这些字体的设备）
/// 上都能正确显示中文，且由 CoreGraphics 自动做子集化嵌入。
///
/// 字体注册是进程级一次性的；注册失败（理论上不会发生）时回退到系统字体，不影响 App 运行。
enum EmbeddedFont {
    static let regularPSName = "NotoSansSC-Regular"
    static let boldPSName = "NotoSansSC-Bold"

    private static let registered: Void = {
        register("NotoSansSC-Regular")
        register("NotoSansSC-Bold")
    }()

    /// 取正文字体（10pt 等）。传 size 与 bold。
    static func font(size: CGFloat, bold: Bool = false) -> CTFont {
        // 触发一次性注册
        _ = registered
        let psName = bold ? boldPSName : regularPSName
        let embedded = CTFontCreateWithName(psName as CFString, size, nil)
        // 若注册成功，PostScript 名应匹配；否则 CTFont 会静默回退到系统字体。
        if let actual = CTFontCopyPostScriptName(embedded) as String?,
           actual == psName {
            return embedded
        }
        // 回退（仅在 bundle 缺字体时走到，例如本地单元测试环境）
        return CTFontCreateWithName("PingFang SC" as CFString, size, nil)
    }

    private static func register(_ resourceName: String) {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "ttf"),
              let data = try? Data(contentsOf: url) else { return }
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            let provider = CGDataProvider(data: CFDataCreate(kCFAllocatorDefault, base, data.count))!
            guard let cgFont = CGFont(provider) else { return }
            var error: Unmanaged<CFError>?
            CTFontManagerRegisterGraphicsFont(cgFont, &error)
            // 已注册过（错误码 "already registered"）是正常的，忽略即可
        }
    }
}
