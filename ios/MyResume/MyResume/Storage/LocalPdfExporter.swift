import Foundation
import CoreGraphics
import CoreText

/// 本地 PDF 导出：用 CoreGraphics + CoreText 直接绘制到 PDF 上下文，纯系统框架，
/// 不依赖服务端 PDFKit(Node) 与内嵌 TTF。中文字体用系统字体（PingFang SC / 等线），
/// 由 CoreText 处理字形，无需 App 内嵌字体文件。
///
/// 版式与 shared/src/style-constants.ts 一致：A4（595×842pt）、1.5cm 边距、
/// 正文 10pt、章节标题 14pt 白字黑底、条目标题 12pt 加粗、要点十进制编号、页脚 9pt。
enum LocalPdfExporter {
    private static let ptPerCm = 72.0 / 2.54
    private static func pt(_ cm: Double) -> CGFloat { CGFloat(cm * ptPerCm) }

    private static let pageW = pt(21)
    private static let pageH = pt(29.7)
    private static let margin = pt(1.5)
    private static let contentW = pageW - margin * 2

    private static let bodySize: CGFloat = 10
    private static let sectionSize: CGFloat = 14
    private static let itemSize: CGFloat = 12
    private static let footerSize: CGFloat = 9
    private static let lineHeight: CGFloat = 14

    /// 绘制上下文封装：持有 CGContext 与游标 y，自动分页。
    private final class Canvas {
        let context: CGContext
        var y: CGFloat
        let fontName: String
        init(context: CGContext, top: CGFloat, fontName: String) {
            self.context = context
            self.y = top
            self.fontName = fontName
        }

        func ensure(_ needed: CGFloat) {
            if y - needed < margin {
                context.endPage()
                y = pageH - margin
            }
        }

        func font(_ size: CGFloat, bold: Bool = false) -> CTFont {
            let suffix = bold ? " Semibold" : ""
            return CTFontCreateWithName("\(fontName)\(suffix)" as CFString, size, nil)
        }

        /// 在游标处绘制一行，并下移一行高。
        func line(_ text: String, size: CGFloat, bold: Bool = false,
                  gray: Bool = false, x: CGFloat? = nil, indent: CGFloat = 0) {
            guard !text.isEmpty else { return }
            ensure(lineHeight)
            let ctFont = font(size, bold: bold)
            var attrs: [String: Any] = [kCTFontAttributeName as String: ctFont]
            let rgb: CGFloat = gray ? 0.5 : 0
            attrs[kCTForegroundColorAttributeName as String] = CGColor(red: rgb, green: rgb, blue: rgb, alpha: 1)
            let cfAttrs = attrs as CFDictionary
            let cfStr = CFAttributedStringCreate(kCFAllocatorDefault, text as CFString, cfAttrs)
            guard let str = cfStr else { return }
            let ctLine = CTLineCreateWithAttributedString(str)
            let px = (x ?? margin) + indent
            context.textMatrix = CGAffineTransform.identity
            context.textPosition = CGPoint(x: px, y: y - size)
            CTLineDraw(ctLine, context)
            y -= lineHeight
        }

        /// 黑底白字的章节标题条。
        func section(_ title: String) {
            let bar = sectionSize + 8
            ensure(bar + 8)
            y -= 2
            context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: margin, y: y - 4, width: contentW, height: bar))
            var attrs: [String: Any] = [kCTFontAttributeName as String: font(sectionSize, bold: true)]
            attrs[kCTForegroundColorAttributeName as String] = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
            guard let str = CFAttributedStringCreate(kCFAllocatorDefault, (" " + title) as CFString, attrs as CFDictionary) else { return }
            let ctLine = CTLineCreateWithAttributedString(str)
            context.textMatrix = CGAffineTransform.identity
            context.textPosition = CGPoint(x: margin, y: y - sectionSize)
            CTLineDraw(ctLine, context)
            y -= bar + 4
        }

        func numbered(_ text: String, index: Int) {
            line("\(index). \(text)", size: bodySize, indent: pt(0.35))
        }
    }

    static func export(data: ResumeData, fontFamily: String) -> Data {
        let family = fontFamily.isEmpty ? "PingFang SC" : fontFamily
        let result = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageW, height: pageH)
        let consumer = CGDataConsumer(data: result as CFMutableData)!
        guard let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return Data()
        }
        ctx.beginPage(mediaBox: &mediaBox)
        let canvas = Canvas(context: ctx, top: pageH - margin, fontName: family)

        // 头部
        if !data.basic.name.isEmpty {
            canvas.line(data.basic.name, size: 18, bold: true)
        }
        var contact: [String] = []
        for value in [data.basic.intention, data.basic.gender, data.basic.age, data.basic.phone, data.basic.email]
        where !value.isEmpty { contact.append(value) }
        if !contact.isEmpty {
            canvas.line(contact.joined(separator: "  "), size: bodySize)
        }
        canvas.y -= 4

        // 教育
        if !data.education.isEmpty {
            canvas.section("教育经历")
            for item in data.education {
                canvas.line("\(item.school)    \(item.period)", size: itemSize, bold: true)
                var sub: [String] = []
                if !item.degree.isEmpty { sub.append(item.degree) }
                if !item.major.isEmpty { sub.append(item.major) }
                canvas.line(sub.joined(separator: " · "), size: bodySize)
            }
        }

        // 技能
        if !data.skills.isEmpty {
            canvas.section("专业技能")
            for (i, item) in data.skills.enumerated() where !item.text.isEmpty {
                canvas.numbered(item.text, index: i + 1)
            }
        }

        // 工作 / 实习
        for (title, items) in [("工作经历", data.work), ("实习经历", data.internship)] where !items.isEmpty {
            canvas.section(title)
            for item in items {
                canvas.line("\(item.company)    \(item.period)", size: itemSize, bold: true)
                if let summary = item.summary, !summary.isEmpty { canvas.line(summary, size: bodySize) }
                for (i, point) in item.points.enumerated() where !point.isEmpty {
                    canvas.numbered(point, index: i + 1)
                }
            }
        }

        // 项目
        if !data.projects.isEmpty {
            canvas.section("项目经历")
            for item in data.projects {
                canvas.line("\(item.name)    \(item.period)", size: itemSize, bold: true)
                var sub: [String] = []
                if let type = item.type, !type.isEmpty { sub.append(type) }
                if !item.techStack.isEmpty { sub.append(item.techStack) }
                canvas.line(sub.joined(separator: " · "), size: bodySize)
                if !item.description.isEmpty { canvas.line(item.description, size: bodySize) }
                for (i, point) in item.points.enumerated() where !point.isEmpty {
                    canvas.numbered(point, index: i + 1)
                }
            }
        }

        // 页脚
        if !data.footer.isEmpty {
            canvas.y -= 6
            canvas.line(data.footer, size: footerSize)
        }

        ctx.endPage()
        return result as Data
    }
}
