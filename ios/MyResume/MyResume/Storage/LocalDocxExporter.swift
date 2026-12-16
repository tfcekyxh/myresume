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
            .init("word/numbering.xml", numberingXML),
            .init("word/_rels/document.xml.rels", documentRelsXML(hasPhoto: photoJPEG != nil)),
            .init("docProps/core.xml", coreXML),
            .init("docProps/app.xml", appXML),
        ] + (photoJPEG.map { [ZipWriter.Entry("word/media/photo.jpeg", $0)] } ?? [])
        return ZipWriter.archive(entries: entries)
    }

    // MARK: - document.xml

    private static func buildDocument(data: ResumeData, photoJPEG: Data?, font: String) -> Data {
        var body = ""

        // 头部：基本信息（姓名/意向 + 联系方式两列表，右侧证件照）
        body += headerSection(data.basic, photo: photoJPEG != nil, font: font)

        // 教育 / 技能 / 工作 / 实习 / 项目
        if !data.education.isEmpty {
            body += sectionTitle("教育经历", font: font)
            for item in data.education {
                body += paragraph(runs: [
                    run(item.school, bold: true, size: halfPoints(12), font: font),
                    tabRun(),
                    run(item.period, color: "7F7F7F", font: font),
                ], font: font)
                var sub = ""
                if !item.degree.isEmpty { sub += item.degree }
                if !item.major.isEmpty { sub += (sub.isEmpty ? "" : " · ") + item.major }
                if !sub.isEmpty { body += paragraph(runs: [run(sub, font: font)], font: font) }
            }
        }

        if !data.skills.isEmpty {
            body += sectionTitle("专业技能", font: font)
            for item in data.skills where !item.text.isEmpty {
                body += numberedParagraph(item.text, font: font)
            }
        }

        for (title, items) in [("工作经历", data.work), ("实习经历", data.internship)] where !items.isEmpty {
            body += sectionTitle(title, font: font)
            for item in items {
                body += paragraph(runs: [
                    run(item.company, bold: true, size: halfPoints(12), font: font),
                    tabRun(), tabRun(),
                    run(item.period, color: "7F7F7F", font: font),
                ], font: font)
                if let summary = item.summary, !summary.isEmpty {
                    body += paragraph(runs: [run(summary, font: font)], font: font)
                }
                for point in item.points where !point.isEmpty {
                    body += numberedParagraph(point, font: font)
                }
            }
        }

        if !data.projects.isEmpty {
            body += sectionTitle("项目经历", font: font)
            for item in data.projects {
                body += paragraph(runs: [
                    run(item.name, bold: true, size: halfPoints(12), font: font),
                    tabRun(), tabRun(),
                    run(item.period, color: "7F7F7F", font: font),
                ], font: font)
                var sub: [String] = []
                if let type = item.type, !type.isEmpty { sub.append(type) }
                if !item.techStack.isEmpty { sub.append(item.techStack) }
                if !sub.isEmpty { body += paragraph(runs: [run(sub.joined(separator: " · "), font: font)], font: font) }
                if !item.description.isEmpty { body += paragraph(runs: [run(item.description, font: font)], font: font) }
                for point in item.points where !point.isEmpty {
                    body += numberedParagraph(point, font: font)
                }
            }
        }

        // 页脚
        if !data.footer.isEmpty {
            body += paragraph(runs: [run(data.footer, size: halfPoints(9), font: font)], font: font)
        }

        // 页面设置 sectPr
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
        var p = "<w:p><w:pPr><w:spacing w:after=\"120\" w:line=\"264\" w:lineRule=\"auto\"/>"
        if photo {
            p += "<w:tabs><w:tab w:val=\"right\" w:pos=\"\(twips(18.6))\"/></w:tabs>"
        }
        p += "</w:pPr>"
        // 姓名（大字号加粗）
        if !basic.name.isEmpty {
            p += run(basic.name, bold: true, size: halfPoints(18), font: font)
        }
        if photo {
            p += tabRun()
            p += """
            <w:r><w:drawing><wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">
            <wp:extent cx="\(twips(1.98) * 635)" cy="\(twips(2.2) * 635)"/>
            <wp:docPr id="1" name="photo"/>
            <a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
            <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
            <pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
            <pic:nvPicPr><pic:cNvPr id="0" name="photo"/><pic:cNvPicPr/></pic:nvPicPr>
            <pic:blipFill><a:blip r:embed="rIdImage" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>
            <pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(twips(1.98) * 635)" cy="\(twips(2.2) * 635)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>
            </pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>
            """
        }
        p += "</w:p>"

        // 联系方式行
        var contact: [String] = []
        for value in [basic.intention, basic.gender, basic.age, basic.phone, basic.email] where !value.isEmpty {
            contact.append(value)
        }
        if !contact.isEmpty {
            p += paragraph(runs: [run(contact.joined(separator: "  "), font: font)], font: font)
        }
        return p
    }

    // MARK: - 段落 / run 构造

    private static func run(_ text: String, bold: Bool = false, size: Int? = nil,
                            color: String? = nil, font: String) -> String {
        let escaped = escapeXML(text)
        var rpr = "<w:rPr><w:rFonts w:ascii=\"\(font)\" w:eastAsia=\"\(font)\" w:hAnsi=\"\(font)\"/>"
        if bold { rpr += "<w:b/>" }
        if let size { rpr += "<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/>" }
        if let color { rpr += "<w:color w:val=\"\(color)\"/>" }
        rpr += "</w:rPr>"
        // xml:space 保留首尾空格
        return "<w:r>\(rpr)<w:t xml:space=\"preserve\">\(escaped)</w:t></w:r>"
    }

    private static func tabRun() -> String { "<w:r><w:tab/></w:r>" }

    private static func paragraph(runs: [String], font: String, align: String? = nil) -> String {
        var ppr = "<w:pPr><w:spacing w:after=\"40\" w:line=\"264\" w:lineRule=\"auto\"/>"
        if let align { ppr += "<w:jc w:val=\"\(align)\"/>" }
        ppr += "</w:pPr>"
        return "<w:p>\(ppr)\(runs.joined())</w:p>"
    }

    private static func numberedParagraph(_ text: String, font: String) -> String {
        let ppr = "<w:pPr><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"1\"/></w:numPr>" +
                  "<w:spacing w:after=\"20\" w:line=\"264\" w:lineRule=\"auto\"/></w:pPr>"
        return "<w:p>\(ppr)\(run(text, font: font))</w:p>"
    }

    private static func sectionTitle(_ title: String, font: String) -> String {
        let ppr = "<w:pPr><w:shd w:val=\"clear\" w:fill=\"000000\"/>" +
                  "<w:spacing w:before=\"120\" w:after=\"60\"/>" +
                  "<w:pBdr><w:bottom w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D9D9D9\"/></w:pBdr>" +
                  "</w:pPr>"
        let r = run(title, bold: true, size: halfPoints(14), color: "FFFFFF", font: font)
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
        </w:styles>
        """.utf8)
    }

    private static let numberingXML = Data("""
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:abstractNum w:abstractNumId="0">
    <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/>
    <w:lvlText w:val="%1."/><w:lvlJc w:val="left"/>
    <w:pPr><w:ind w:left="198" w:hanging="198"/></w:pPr>
    </w:lvl>
    </w:abstractNum>
    <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
    </w:numbering>
    """.utf8)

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
