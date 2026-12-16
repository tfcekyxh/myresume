import Foundation

/// 时间格式化。服务端时间列是 timestamp_ms，JSON 序列化为 ISO 8601 字符串。
enum DateFormatting {
    /// 解析服务端返回的 ISO 8601（含毫秒与 Z）。解析失败返回 1970，避免崩溃。
    static func parse(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: iso) {
            return date
        }
        // 有些序列化不带毫秒
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: iso) ?? Date(timeIntervalSince1970: 0)
    }

    /// 列表与版本页展示用：2026/09/18 14:30，与 Web 的 zh-CN toLocaleString 观感一致。
    static func display(_ iso: String) -> String {
        let date = parse(iso)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy/MM/dd HH:mm"
        return formatter.string(from: date)
    }

    /// 导出文件名用的日期：2026-09-18（与服务端 filename* 一致）。
    static func fileDate(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
