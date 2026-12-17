import Foundation

/// 本地 docx 导出：直接生成 OOXML（.docx = ZIP of XML），不依赖服务端 `docx` 库。
/// 版式常量与 shared/src/style-constants.ts 保持一致：A4、1.5cm 边距、正文 10pt、
/// 章节标题 14pt 白字黑底、条目标题 12pt 加粗、要点 10pt 十进制编号、页脚 9pt。
enum LocalDocxExporter {
    // 单位换算（与 style-constants.ts 一致）
    private static let twipsPerCm = 1440.0 / 2.54
    private static func twips(_ cm: Double) -> Int { Int(round(cm * twipsPerCm)) }
    private static func halfPoints(_ pt: Int) -> Int { pt * 2 }

    static func export(data: ResumeData, photoJPEG: Data?, fontFamily: String) -> Data {
        let families = fontFamily.isEmpty ? "DengXian" : fontFamily
        let document = buildDocument(data: data, photoJPEG: photoJPEG, font: families)
        let entries: [ZipWriter.Entry] = [
            .init("[Content_Types].xml", contentTypesXML),
            .init("_rels/.rels", rootRelsXML),
            .init("word/document.xml", document),
            .init("word/styles.xml", stylesXML(font: families)),
            .init("word/numbering.xml", numberingXML()),
            .init("word/_rels/document.xml.rels", documentRelsXML(hasPhoto: photoJPEG != nil)),
            .init("docProps/core.xml", coreXML),
            .init("docProps/app.xml", appXML),
        ] + (photoJPEG.map { [ZipWriter.Entry("word/media/photo.jpeg", $0)] } ?? [])
        return ZipWriter.archive(entries: entries)
    }

    // MARK: - document.xml

    private static func buildDocument(data: ResumeData, photoJPEG: Data?, font: String) -> Data {
        var body = ""
        var numId = 1 // 每个要点模块用独立编号实例，从头计数（与 docx.ts 一致）

        // 头部：两列表格（左文字 / 右证件照），与 docx.ts header() 一致
        body += headerSection(data.basic, photo: photoJPEG != nil, font: font)

        if !data.education.isEmpty {
            body += sectionTitle("教育经历", font: font)
            for item in data.education {
                body += titleRow([item.school, item.degree, item.major], period: item.period, font: font)
            }
            body += spacerParagraph()
        }

        let skills = data.skills.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if !skills.isEmpty {
            body += sectionTitle("专业技能", font: font)
            for skill in skills { body += numberedParagraph(skill.text, numId: numId, font: font) }
            numId += 1
            body += spacerParagraph()
        }

        for (title, items) in [("工作经历", data.work), ("实习经历", data.internship)] where !items.isEmpty {
            body += sectionTitle(title, font: font)
            for item in items {
                body += titleRow([item.company, item.role], period: item.period, font: font)
                if let summary = item.summary, !summary.isEmpty {
                    body += paragraph(runs: [run(summary, font: font)], font: font)
                }
                for point in item.points where !point.isEmpty {
                    body += numberedParagraph(point, numId: numId, font: font)
                }
                numId += 1
            }
            body += spacerParagraph()
        }

        if !data.projects.isEmpty {
            body += sectionTitle("项目经历", font: font)
            for item in data.projects {
                body += titleRow([item.name, item.type], period: item.period, font: font)
                if !item.description.isEmpty { body += paragraph(runs: [run(item.description, font: font)], font: font) }
                if !item.techStack.isEmpty {
                    body += paragraph(runs: [
                        run("技术栈：", bold: true, font: font), run(item.techStack, font: font)
                    ], font: font)
                }
                for point in item.points where !point.isEmpty {
                    body += numberedParagraph(point, numId: numId, font: font)
                }
                numId += 1
            }
            body += spacerParagraph()
        }

        if !data.footer.isEmpty {
            body += paragraph(runs: [run(data.footer, size: halfPoints(9), font: font)], font: font)
        }

        body += sectPr()

        let xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        <w:body>\(body)</w:body>
        </w:document>
        """
        return Data(xml.utf8)
    }

    // MARK: - 头部

    private static func headerSection(_ basic: BasicInfo, photo: Bool, font: String) -> String {
        // 左列：姓名（黑色 24pt 粗体）+ 求职意向（中灰）+ 联系方式（中灰）
        var left = ""
        if !basic.name.isEmpty {
            left += "<w:p><w:pPr><w:spacing w:line=\"264\"/></w:pPr>" +
                    run(basic.name, bold: true, size: halfPoints(24), color: "1A1A1A", font: font) + "</w:p>"
        }
        if !basic.intention.trimmingCharacters(in: .whitespaces).isEmpty {
            left += "<w:p><w:pPr><w:spacing w:line=\"264\"/></w:pPr>" +
                    run(basic.intention, color: "737373", font: font) + "</w:p>"
        }
        let contact = [basic.gender, basic.age, basic.phone, basic.email]
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if !contact.isEmpty {
            left += "<w:p><w:pPr><w:spacing w:line=\"264\"/></w:pPr>" +
                    run(contact.joined(separator: "  ·  "), color: "737373", font: font) + "</w:p>"
        }
        let noBorders = "<w:tcBorders>" +
            ["top","left","bottom","right"].map { "<w:\($0) w:val=\"none\" w:color=\"auto\" w:sz=\"0\"/>" }.joined() +
            "</w:tcBorders>"
        let leftCell = "<w:tc><w:tcPr>\(noBorders)</w:tcPr>\(left)</w:tc>"
        var rightCell = "<w:tc><w:tcPr>\(noBorders)</w:tcPr><w:p/></w:tc>"
        if photo {
            rightCell = "<w:tc><w:tcPr>\(noBorders)</w:tcPr><w:p><w:r><w:drawing>" +
                "<wp:inline xmlns:wp=\"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing\">" +
                "<wp:extent cx=\"\(twips(1.98) * 635)\" cy=\"\(twips(2.2) * 635)\"/>" +
                "<wp:docPr id=\"1\" name=\"photo\"/>" +
                "<a:graphic xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\">" +
                "<a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/picture\">" +
                "<pic:pic xmlns:pic=\"http://schemas.openxmlformats.org/drawingml/2006/picture\">" +
                "<pic:nvPicPr><pic:cNvPr id=\"0\" name=\"photo\"/><pic:cNvPicPr/></pic:nvPicPr>" +
                "<pic:blipFill><a:blip r:embed=\"rIdImage\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"/>" +
                "<a:stretch><a:fillRect/></a:stretch></pic:blipFill>" +
                "<pic:spPr><a:xfrm><a:off x=\"0\" y=\"0\"/>" +
                "<a:ext cx=\"\(twips(1.98) * 635)\" cy=\"\(twips(2.2) * 635)\"/></a:xfrm>" +
                "<a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></pic:spPr>" +
                "</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p></w:tc>"
        }
        let textW = twips(21 - 3 - 1.98 - 0.75)
        let photoW = twips(1.98)
        return "<w:tbl><w:tblPr><w:tblW w:w=\"\(twips(18))\" w:type=\"dxa\"/>" +
            "<w:tblBorders><w:top w:val=\"none\" w:sz=\"0\"/><w:left w:val=\"none\" w:sz=\"0\"/>" +
            "<w:bottom w:val=\"none\" w:sz=\"0\"/><w:right w:val=\"none\" w:sz=\"0\"/>" +
            "<w:insideH w:val=\"none\" w:sz=\"0\"/><w:insideV w:val=\"none\" w:sz=\"0\"/></w:tblBorders></w:tblPr>" +
            "<w:tblGrid><w:gridCol w:w=\"\(textW)\"/><w:gridCol w:w=\"\(photoW)\"/></w:tblGrid>" +
            "<w:tr>\(leftCell)\(rightCell)</w:tr></w:tbl>"
    }

    // MARK: - 段落 / run 构造

    private static func run(_ text: String, bold: Bool = false, size: Int? = nil,
                            color: String? = nil, shading: String? = nil, font: String) -> String {
        let escaped = escapeXML(text)
        var rpr = "<w:rPr><w:rFonts w:ascii=\"\(font)\" w:eastAsia=\"\(font)\" w:hAnsi=\"\(font)\"/>"
        if bold { rpr += "<w:b/><w:bCs/>" }
        if let color { rpr += "<w:color w:val=\"\(color)\"/>" }
        if let size { rpr += "<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/>" }
        if let shading { rpr += "<w:shd w:fill=\"\(shading)\" w:val=\"clear\"/>" }
        rpr += "</w:rPr>"
        return "<w:r>\(rpr)<w:t xml:space=\"preserve\">\(escaped)</w:t></w:r>"
    }

    /// 条目标题行：段落制表位 left 1984/2778 + right 10205，各栏用制表符分隔，时间灰色右对齐。
    private static func titleRow(_ columns: [String?], period: String?, font: String) -> String {
        let parts = columns.compactMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var ppr = "<w:pPr><w:tabs>" +
            "<w:tab w:val=\"left\" w:pos=\"1984\"/>" +
            "<w:tab w:val=\"left\" w:pos=\"2778\"/>" +
            "<w:tab w:val=\"right\" w:pos=\"10205\"/>" +
            "</w:tabs><w:spacing w:line=\"264\"/><w:ind w:left=\"0\" w:right=\"0\"/></w:pPr>"
        var runs = ""
        if let first = parts.first {
            runs += run(first, bold: true, size: halfPoints(12), font: font)
        }
        // 后续栏前文本带一个制表符，跳到对应制表位
        for part in parts.dropFirst() {
            runs += run("\t" + part, font: font)
        }
        if let period, !period.trimmingCharacters(in: .whitespaces).isEmpty {
            runs += run("\t" + period, color: "7F7F7F", font: font)
        }
        return "<w:p>\(ppr)\(runs)</w:p>"
    }

    private static func paragraph(runs: [String], font: String, align: String? = nil) -> String {
        var ppr = "<w:pPr><w:spacing w:line=\"264\"/>"
        if let align { ppr += "<w:jc w:val=\"\(align)\"/>" }
        ppr += "</w:pPr>"
        return "<w:p>\(ppr)\(runs.joined())</w:p>"
    }

    private static func spacerParagraph() -> String {
        "<w:p><w:pPr><w:spacing w:line=\"264\"/></w:pPr></w:p>"
    }

    private static func numberedParagraph(_ text: String, numId: Int, font: String) -> String {
        let ppr = "<w:pPr><w:pStyle w:val=\"ListParagraph\"/>" +
                  "<w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"\(numId)\"/></w:numPr>" +
                  "<w:spacing w:line=\"264\"/></w:pPr>"
        return "<w:p>\(ppr)\(run(text, font: font))</w:p>"
    }

    /// 章节标题：黑底白字标签——黑底用 run 级底纹（只盖文字，不通栏）+ 紧贴的浅灰下边框。
    private static func sectionTitle(_ title: String, font: String) -> String {
        // 段后留 5pt，下边框紧挨文字；w:space=1 让线贴近文字下沿
        let ppr = "<w:pPr><w:pBdr><w:bottom w:val=\"single\" w:color=\"BFBFBF\" w:sz=\"6\" w:space=\"0\"/></w:pBdr>" +
                  "<w:spacing w:before=\"200\" w:after=\"80\" w:line=\"240\"/></w:pPr>"
        // shading 放在 run 上：只给文字加底纹，不会铺满整行
        let r = run(title, bold: true, size: halfPoints(14), color: "FFFFFF",
                    shading: "1A1A1A", font: font)
        return "<w:p>\(ppr)\(r)</w:p>"
    }

    private static func sectPr() -> String {
        let top = twips(1.5), left = twips(1.5)
        return """
        <w:sectPr>
        <w:pgSz w:w="\(twips(21))" w:h="\(twips(29.7))"/>
        <w:pgMar w:top="\(top)" w:right="\(twips(1.5))" w:bottom="\(twips(1.5))" w:left="\(left)" w:header="0" w:footer="0" w:gutter="0"/>
        </w:sectPr>
        """
    }

    private static func escapeXML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    // MARK: - 固定 XML 部件

    private static let contentTypesXML = Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Default Extension="jpeg" ContentType="image/jpeg"/>
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
    <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
    <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
    <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
    </Types>
    """.utf8)

    private static let rootRelsXML = Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
    <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
    <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
    </Relationships>
    """.utf8)

    private static func documentRelsXML(hasPhoto: Bool) -> Data {
        let photoRel = hasPhoto ? """
        <Relationship Id="rIdImage" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/photo.jpeg"/>
        """ : ""
        return Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>
        \(photoRel)
        </Relationships>
        """.utf8)
    }

    private static func stylesXML(font: String) -> Data {
        Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        <w:docDefaults><w:rPrDefault><w:rPr>
        <w:rFonts w:ascii="\(font)" w:eastAsia="\(font)" w:hAnsi="\(font)"/>
        <w:sz w:val="20"/><w:szCs w:val="20"/>
        </w:rPr></w:rPrDefault></w:docDefaults>
        <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
        <w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/>
        <w:basedOn w:val="Normal"/></w:style>
        </w:styles>
        """.utf8)
    }

    /// 每个要点模块用独立 numId（都指向同一 abstractNum，因此各自从 1 开始计数）。
    private static func numberingXML() -> Data {
        var nums = ""
        for id in 1...20 { nums += "<w:num w:numId=\"\(id)\"><w:abstractNumId w:val=\"0\"/></w:num>" }
        return Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        <w:abstractNum w:abstractNumId="0">
        <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>
        <w:lvlText w:val="%1."/><w:lvlJc w:val="left"/>
        <w:rPr><w:color w:val="737373"/></w:rPr>
        <w:pPr><w:ind w:left="227" w:hanging="227"/></w:pPr>
        </w:lvl>
        </w:abstractNum>
        \(nums)
        </w:numbering>
        """.utf8)
    }

    private static let coreXML = Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
      xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>简历</dc:title><dc:creator>MyResume</dc:creator>
    </cp:coreProperties>
    """.utf8)

    private static let appXML = Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
    <Application>MyResume iOS</Application>
    </Properties>
    """.utf8)
}
