import Foundation
import CoreGraphics
import CoreText

/// 本地 PDF 导出：现代简约版式（用户在 3 套样例中选定），字体用 App 内嵌的 NotoSansSC。
/// 风格：纯黑白灰，靠字重（粗/正常）与灰度做强弱；章节标题黑色粗体 + 紧贴下沿的浅灰横线。
/// 条目标题加粗 + 时间右对齐、要点编号用主题色、页脚细分隔线。A4 / 1.6cm 边距。
enum LocalPdfExporter {
    private static let ptPerCm = 72.0 / 2.54
    private static func pt(_ cm: Double) -> CGFloat { CGFloat(cm * ptPerCm) }

    private static let pageW = pt(21)
    private static let pageH = pt(29.7)
    private static let margin = pt(1.6)
    private static let contentW = pageW - margin * 2
    private static let contentBottom = pageH - pt(1.5)

    private static let nameSize: CGFloat = 24
    private static let bodySize: CGFloat = 10.5
    private static let sectionSize: CGFloat = 14
    private static let itemSize: CGFloat = 11
    private static let footerSize: CGFloat = 9
    private static let lineSpacing: CGFloat = 1.35

    // 纯黑白灰：靠字重（粗/正常）与灰度做强弱，不用彩色。
    // 黑=标题/条目标题（粗体）、深灰=正文、中灰=时间/联系方式/编号、浅灰=横线
    private static let title = CGColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1)   // 近黑，粗体标题
    private static let black = CGColor(red: 0.20, green: 0.20, blue: 0.20, alpha: 1)   // 深灰，正文
    private static let gray = CGColor(red: 0.45, green: 0.45, blue: 0.45, alpha: 1)    // 中灰，次要信息
    private static let faint = CGColor(red: 0.78, green: 0.78, blue: 0.78, alpha: 1)   // 浅灰，横线
    private static let accent = gray // 编号/横线走中灰，保留名字以少改调用点
    private static let tagBg = CGColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1)   // 章节标签黑底
    private static let tagText = CGColor(red: 1, green: 1, blue: 1, alpha: 1)          // 章节标签白字

    // MARK: - 绘制上下文

    private final class Canvas {
        let context: CGContext
        /// 距页面顶部的距离（向下增长），绘制时用 cgY 转成 CoreGraphics 的左下原点坐标。
        var y: CGFloat
        init(_ ctx: CGContext) { self.context = ctx; self.y = margin }
        func cgY(_ topDistance: CGFloat) -> CGFloat { pageH - topDistance }

        func ascenderRatio(_ font: CTFont) -> CGFloat {
            let asc = CTFontGetAscent(font)
            let desc = CTFontGetDescent(font)
            let leading = CTFontGetLeading(font)
            return asc / (asc + desc + leading)
        }

        func lineHeight(_ font: CTFont) -> CGFloat {
            (CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)) * lineSpacing
        }

        func ensure(_ needed: CGFloat) {
            if y + needed > contentBottom {
                context.endPage()
                var box = CGRect(x: 0, y: 0, width: pageW, height: pageH)
                context.beginPage(mediaBox: &box)
                y = margin
            }
        }

        @discardableResult
        func text(_ string: String, at x: CGFloat, baseline: CGFloat,
                  font: CTFont, color: CGColor) -> CGFloat {
            guard !string.isEmpty else { return 0 }
            let attrs: [String: Any] = [
                kCTFontAttributeName as String: font,
                kCTForegroundColorAttributeName as String: color,
            ]
            let cfStr = CFAttributedStringCreate(kCFAllocatorDefault, string as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(cfStr)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: x, y: cgY(baseline))
            CTLineDraw(line, context)
            return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        }

        func width(of string: String, font: CTFont) -> CGFloat {
            let attrs: [String: Any] = [kCTFontAttributeName as String: font]
            let cfStr = CFAttributedStringCreate(kCFAllocatorDefault, string as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(cfStr)
            return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        }

        func wrapped(_ string: String, x: CGFloat, width maxWidth: CGFloat,
                     font: CTFont, color: CGColor) -> CGFloat {
            let lines = breakLines(string, font: font, maxWidth: maxWidth)
            let lh = lineHeight(font)
            let asc = ascenderRatio(font) * CTFontGetSize(font)
            for lineText in lines {
                ensure(lh)
                text(lineText, at: x, baseline: y + asc, font: font, color: color)
                y += lh
            }
            return lh * CGFloat(max(lines.count, 1))
        }

        private func breakLines(_ string: String, font: CTFont, maxWidth: CGFloat) -> [String] {
            guard !string.isEmpty else { return [] }
            var result: [String] = []
            var current = ""
            for ch in string {
                if ch == "\n" {
                    result.append(current); current = ""; continue
                }
                let candidate = current + String(ch)
                if width(of: candidate, font: font) > maxWidth && !current.isEmpty {
                    result.append(current)
                    current = String(ch)
                } else {
                    current = candidate
                }
            }
            if !current.isEmpty { result.append(current) }
            return result.isEmpty ? [""] : result
        }
    }

    // MARK: - 主流程

    static func export(data: ResumeData, fontFamily: String) -> Data {
        _ = fontFamily // 本地版统一用内嵌 NotoSansSC
        let output = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: pageW, height: pageH)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        ctx.beginPage(mediaBox: &box)
        let canvas = Canvas(ctx)

        let nameFont = EmbeddedFont.font(size: nameSize, bold: true)
        let bodyFont = EmbeddedFont.font(size: bodySize)
        let bodyBold = EmbeddedFont.font(size: bodySize, bold: true)
        let itemFont = EmbeddedFont.font(size: itemSize, bold: true)
        let sectionFont = EmbeddedFont.font(size: sectionSize, bold: true)
        let footerFont = EmbeddedFont.font(size: footerSize)

        drawHeader(data, canvas: canvas, bodyFont: bodyFont, nameFont: nameFont)

        if !data.education.isEmpty {
            section("教育经历", canvas: canvas, font: sectionFont, bodyFont: bodyFont)
            for item in data.education {
                titleRow([item.school, item.degree, item.major], period: item.period,
                         canvas: canvas, itemFont: itemFont, bodyFont: bodyFont)
            }
            spacer(canvas, bodyFont: bodyFont)
        }

        let skills = data.skills.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if !skills.isEmpty {
            section("专业技能", canvas: canvas, font: sectionFont, bodyFont: bodyFont)
            points(skills.map { $0.text }, canvas: canvas, font: bodyFont)
            spacer(canvas, bodyFont: bodyFont)
        }

        let groups: [(String, [Any])] = [
            ("工作经历", data.work), ("实习经历", data.internship), ("项目经历", data.projects)
        ]
        for (title, items) in groups where !items.isEmpty {
            section(title, canvas: canvas, font: sectionFont, bodyFont: bodyFont)
            for (i, raw) in items.enumerated() {
                if i > 0 { spacer(canvas, bodyFont: bodyFont) }
                if title == "项目经历", let p = raw as? ProjectItem {
                    titleRow([p.name, p.type], period: p.period, canvas: canvas,
                             itemFont: itemFont, bodyFont: bodyFont)
                    if !p.description.isEmpty {
                        paragraph(p.description, canvas: canvas, font: bodyFont)
                    }
                    if !p.techStack.isEmpty {
                        let label = "技术栈："
                        let boldW = canvas.width(of: label, font: bodyBold)
                        canvas.text(label, at: margin,
                                    baseline: canvas.y + canvas.ascenderRatio(bodyBold) * bodySize,
                                    font: bodyBold, color: black)
                        _ = canvas.wrapped(p.techStack, x: margin + boldW,
                                           width: contentW - boldW, font: bodyFont, color: black)
                    }
                    points(p.points, canvas: canvas, font: bodyFont)
                } else if let e = raw as? ExperienceItem {
                    titleRow([e.company, e.role], period: e.period, canvas: canvas,
                             itemFont: itemFont, bodyFont: bodyFont)
                    if let summary = e.summary, !summary.isEmpty {
                        paragraph(summary, canvas: canvas, font: bodyFont)
                    }
                    points(e.points, canvas: canvas, font: bodyFont)
                }
            }
            spacer(canvas, bodyFont: bodyFont)
        }

        if !data.footer.trimmingCharacters(in: .whitespaces).isEmpty {
            canvas.y += 8
            // 页脚上方细分隔线
            canvas.context.setStrokeColor(faint)
            canvas.context.setLineWidth(0.5)
            canvas.context.move(to: CGPoint(x: margin, y: canvas.cgY(canvas.y)))
            canvas.context.addLine(to: CGPoint(x: margin + contentW, y: canvas.cgY(canvas.y)))
            canvas.context.strokePath()
            canvas.y += 4
            _ = canvas.wrapped(data.footer, x: margin, width: contentW, font: footerFont, color: gray)
        }

        ctx.endPage()
        ctx.closePDF()
        return output as Data
    }

    // MARK: - 模块绘制

    private static func drawHeader(_ data: ResumeData, canvas: Canvas,
                                   bodyFont: CTFont, nameFont: CTFont) {
        let basic = data.basic
        // 姓名：大字号、黑色粗体
        canvas.text(basic.name, at: margin, baseline: canvas.y + canvas.ascenderRatio(nameFont) * nameSize,
                    font: nameFont, color: Self.title)
        canvas.y += canvas.lineHeight(nameFont) * 0.9
        // 求职意向：主题色
        if !basic.intention.trimmingCharacters(in: .whitespaces).isEmpty {
            canvas.text(basic.intention, at: margin,
                        baseline: canvas.y + canvas.ascenderRatio(bodyFont) * bodySize,
                        font: bodyFont, color: accent)
            canvas.y += canvas.lineHeight(bodyFont)
        }
        // 联系方式：灰色，点分隔
        let contact = [basic.gender, basic.age, basic.phone, basic.email]
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .joined(separator: "  ·  ")
        if !contact.isEmpty {
            canvas.text(contact, at: margin,
                        baseline: canvas.y + canvas.ascenderRatio(bodyFont) * bodySize,
                        font: bodyFont, color: gray)
            canvas.y += canvas.lineHeight(bodyFont)
        }
        canvas.y += 2
    }

    /// 章节标题：黑底白字标签（黑底只盖文字宽度，非通栏）+ 紧贴标签的浅灰横线。
    private static func section(_ title: String, canvas: Canvas, font: CTFont, bodyFont: CTFont) {
        canvas.y += 10 // 模块间距
        canvas.ensure(canvas.lineHeight(font) + canvas.lineHeight(bodyFont) * 2)
        let top = canvas.y
        // 按字体实际升降部精确计算，让白字底部紧贴标签底（横线），不按行距留大空隙
        let asc = CTFontGetAscent(font)
        let desc = CTFontGetDescent(font)
        let padY: CGFloat = 2        // 文字上下各留 2pt，底部到横线只有 2pt
        let padX: CGFloat = 5
        let tagH = asc + desc + padY * 2
        let baseline = top + padY + asc
        let textW = canvas.width(of: title, font: font)

        // 黑底只盖住标题文字（左右各留 5pt padding），不通栏
        canvas.context.setFillColor(tagBg)
        canvas.context.fill(CGRect(x: margin, y: canvas.cgY(top + tagH),
                                   width: textW + padX * 2, height: tagH))
        canvas.text(title, at: margin + padX, baseline: baseline, font: font, color: tagText)

        // 横线紧贴标签下沿，铺满内容宽度
        let lineY = top + tagH
        canvas.context.setStrokeColor(faint)
        canvas.context.setLineWidth(0.8)
        canvas.context.move(to: CGPoint(x: margin, y: canvas.cgY(lineY)))
        canvas.context.addLine(to: CGPoint(x: margin + contentW, y: canvas.cgY(lineY)))
        canvas.context.strokePath()

        canvas.y = lineY + 7
    }

    /// 条目标题行：多栏固定位置、首栏粗体、时间灰色右对齐——复刻 pdf.ts titleRow。
    private static func titleRow(_ columns: [String?], period: String?,
                                 canvas: Canvas, itemFont: CTFont, bodyFont: CTFont) {
        let parts = columns.compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let hasPeriod = period.map { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false
        guard !parts.isEmpty || hasPeriod else { return }

        canvas.ensure(canvas.lineHeight(itemFont) + canvas.lineHeight(bodyFont))
        let top = canvas.y
        let baseline = top + canvas.ascenderRatio(itemFont) * itemSize

        if let first = parts.first {
            canvas.text(first, at: margin, baseline: baseline, font: itemFont, color: black)
        }
        let starts = [pt(3.5), pt(4.9)]
        for (i, part) in parts.dropFirst().enumerated() where i < starts.count {
            canvas.text(part, at: margin + starts[i], baseline: baseline, font: bodyFont, color: black)
        }
        if let period, hasPeriod {
            let w = canvas.width(of: period, font: bodyFont)
            canvas.text(period, at: margin + contentW - w, baseline: baseline,
                        font: bodyFont, color: gray)
        }
        canvas.y = top + canvas.lineHeight(itemFont)
    }

    private static func paragraph(_ text: String, canvas: Canvas, font: CTFont) {
        _ = canvas.wrapped(text, x: margin, width: contentW, font: font, color: black)
    }

    /// 十进制编号 + 悬挂缩进——复刻 pdf.ts points。
    private static func points(_ list: [String], canvas: Canvas, font: CTFont) {
        let indent = pt(0.35)
        let valid = list.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        for (i, point) in valid.enumerated() {
            let lh = canvas.lineHeight(font)
            canvas.ensure(lh)
            let top = canvas.y
            let asc = canvas.ascenderRatio(font) * bodySize
            canvas.text("\(i + 1).", at: margin, baseline: top + asc, font: font, color: accent)
            _ = canvas.wrapped(point, x: margin + indent, width: contentW - indent,
                               font: font, color: black)
        }
    }

    private static func spacer(_ canvas: Canvas, bodyFont: CTFont) {
        canvas.y += canvas.lineHeight(bodyFont)
    }
}
