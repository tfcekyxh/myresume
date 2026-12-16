import Foundation

/// docx 导出字体探测，与 shared/style-constants.ts 的 FONT_CANDIDATES / FONT.body 对齐。
///
/// Web 版用 canvas 测宽探测本机字体；iOS 没有 canvas，改由 UI 层用 UIFont.familyNames
/// 取到已安装字体名集合传进来，这里只做「按优先级选第一个可用」的纯逻辑。
/// 这样核心判断保持 Foundation-only，可被编译器完整检查，也便于测试。
enum FontDetector {
    /// 与后端白名单一致，按优先级排列。
    static let candidates: [String] = [
        "PingFang SC", "DengXian", "Microsoft YaHei", "Source Han Sans SC", "SimSun", "SimHei"
    ]

    /// 兜底字体，对应 FONT.body = DengXian。
    static let fallbackFamily = "DengXian"

    /// 从已安装字体集合中选出优先级最高的候选，没有则返回兜底。
    static func detect(installedFamilies: Set<String>) -> String {
        for candidate in candidates where installedFamilies.contains(candidate) {
            return candidate
        }
        return fallbackFamily
    }
}
