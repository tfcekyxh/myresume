import Foundation
import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import Compression
import PDFKit

/// 证件照压缩：对应 client/src/lib/photo.ts 的 compressPhoto。
///
/// Web 用 createImageBitmap + canvas 居中裁剪(cover)后缩放；iOS 用 UIGraphicsImageRenderer
/// 做等价处理：按目标宽高比居中裁剪再缩放，输出 JPEG base64（无 data URL 前缀）。
/// 目标像素与质量常量与 shared/style-constants.ts 的 PHOTO 一致。
enum PhotoCompressor {
    static let pixelWidth = 234   // round(1.98/2.54*300)
    static let pixelHeight = 260  // round(2.2/2.54*300)
    static let jpegQuality: CGFloat = 0.85

    /// 把选中的照片压缩成目标尺寸的 JPEG base64 字符串。
    static func compress(image: UIImage) throws -> String {
        let targetSize = CGSize(width: pixelWidth, height: pixelHeight)
        // 用 CGFloat 运算，避免 Int 相除后与 CGFloat 比较类型不匹配
        let targetRatio = CGFloat(pixelWidth) / CGFloat(pixelHeight)  // 0.9
        let sourceRatio = image.size.width / image.size.height

        // cover：按目标比例裁中间一块
        var sourceRect = CGRect(origin: .zero, size: image.size)
        if sourceRatio > targetRatio {
            let newWidth = image.size.height * targetRatio
            sourceRect = CGRect(
                x: (image.size.width - newWidth) / 2, y: 0,
                width: newWidth, height: image.size.height
            )
        } else {
            let newHeight = image.size.width / targetRatio
            sourceRect = CGRect(
                x: 0, y: (image.size.height - newHeight) / 2,
                width: image.size.width, height: newHeight
            )
        }

        guard let cropped = image.cgImage?.cropping(to: sourceRect) else {
            throw PhotoError.compressFailed
        }
        let scaled = UIImage(cgImage: cropped)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let output = renderer.image { _ in
            scaled.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let data = output.jpegData(compressionQuality: jpegQuality) else {
            throw PhotoError.compressFailed
        }
        return data.base64EncodedString()
    }

    enum PhotoError: LocalizedError {
        case compressFailed
        var errorDescription: String? { "照片处理失败，请换一张图片重试" }
    }
}

/// 用 UIFont 取已安装字体名，交给 FontDetector 做纯逻辑判断。
enum FontBridge {
    static func detectDocxFont() -> String {
        let installed = Set(UIFont.familyNames)
        return FontDetector.detect(installedFamilies: installed)
    }
}

// MARK: - 文件文字提取（导入简历）

/// 对应 client/src/lib/import-file.ts。
/// 与 Web 的差异：Web 用 mammoth + pdfjs-dist 在浏览器本地解析；iOS 上
/// - .txt/.md 直接按 UTF-8 读；
/// - .docx 用系统 ZIP 解压 + XML 提取 w:t 文本（无需第三方库，替代 mammoth）；
/// - .pdf 用系统 PDFKit 逐页提取文本层（替代 pdfjs）。扫描版无文本层，明确提示不支持。
enum ResumeFileExtractor {
    static let maxFileBytes = 10 * 1024 * 1024
    static let minTextLength = 20
    static let maxTextLength = 50_000

    enum ExtractError: LocalizedError {
        case tooLarge, unsupportedFormat, noText, corrupt
        var errorDescription: String? {
            switch self {
            case .tooLarge: return "文件不能超过 10MB"
            case .unsupportedFormat: return "仅支持 .txt、.md、.docx、.pdf 格式"
            case .noText: return "未能提取到文字，扫描件 / 图片型 PDF 暂不支持，可改为直接粘贴文本"
            case .corrupt: return "文件无法读取，可能已损坏或加密"
            }
        }
    }

    static func extract(from url: URL) async throws -> String {
        let data = try Data(contentsOf: url)
        guard data.count <= maxFileBytes else { throw ExtractError.tooLarge }

        let ext = url.pathExtension.lowercased()
        let text: String
        switch ext {
        case "txt", "md", "markdown":
            text = String(data: data, encoding: .utf8) ?? ""
        case "docx":
            text = try extractDocx(data)
        case "pdf":
            text = try extractPdf(url)
        default:
            throw ExtractError.unsupportedFormat
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if ext == "pdf" && trimmed.utf8.count < minTextLength {
            throw ExtractError.noText
        }
        return String(trimmed.prefix(maxTextLength))
    }

    // docx 是 ZIP 包，正文在 word/document.xml。用系统 Compression 解压后用
    // XMLParser 提取所有 <w:t> 文本节点，段落边界补换行。
    private static func extractDocx(_ data: Data) throws -> String {
        guard let xml = ZipReader.readFile(named: "word/document.xml", in: data) else {
            throw ExtractError.corrupt
        }
        let parser = DocxTextParser()
        guard parser.parse(xml) else { throw ExtractError.corrupt }
        let result = parser.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.isEmpty { throw ExtractError.noText }
        return result
    }

    private static func extractPdf(_ url: URL) throws -> String {
        guard let document = PDFDocument(url: url) else { throw ExtractError.corrupt }
        var pages: [String] = []
        for i in 0..<document.pageCount {
            if let page = document.page(at: i), let text = page.string {
                pages.append(text)
            }
        }
        return pages.joined(separator: "\n")
    }
}

/// 极简 ZIP 读取：定位 local file header，取 deflate 数据用 Compression 解压。
/// 只用于从 docx 里读一个已知条目，不实现完整 ZIP（够用且零依赖）。
enum ZipReader {
    static func readFile(named name: String, in zip: Data) -> Data? {
        let bytes = [UInt8](zip)
        let signature: [UInt8] = [0x50, 0x4B, 0x03, 0x04] // PK\x03\x04
        var offset = 0

        while offset + 30 <= bytes.count {
            guard Array(bytes[offset..<offset + 4]) == signature else { return nil }
            let compression = UInt16(bytes[offset + 8]) | (UInt16(bytes[offset + 9]) << 8)
            let compressedSize = UInt32(bytes[offset + 18]) | (UInt32(bytes[offset + 19]) << 8)
                | (UInt32(bytes[offset + 20]) << 16) | (UInt32(bytes[offset + 21]) << 24)
            let nameLen = UInt16(bytes[offset + 26]) | (UInt16(bytes[offset + 27]) << 8)
            let extraLen = UInt16(bytes[offset + 28]) | (UInt16(bytes[offset + 29]) << 8)

            let nameStart = offset + 30
            let nameEnd = nameStart + Int(nameLen)
            guard nameEnd <= bytes.count else { return nil }
            let fileName = String(bytes: bytes[nameStart..<nameEnd], encoding: .utf8) ?? ""

            let dataStart = nameEnd + Int(extraLen)
            let dataEnd = dataStart + Int(compressedSize)
            guard dataEnd <= bytes.count else { return nil }

            if fileName == name {
                let raw = Array(bytes[dataStart..<dataEnd])
                if compression == 0 { return Data(raw) } // stored
                return inflate(raw, expectedSize: nil)
            }

            offset = dataEnd
        }
        return nil
    }

    /// docx 里 word/document.xml 用的是 raw deflate（ZIP 的 method 8）。
    /// libcompression 没有 raw-deflate 算法常量，标准做法是前置 2 字节 zlib 头
    /// （0x78 0x01）后用 COMPRESSION_ZLIB 流式解压；读到 deflate 结束即返回，不依赖尾部校验。
    private static func inflate(_ data: [UInt8], expectedSize: Int?) -> Data? {
        let capacity = expectedSize.map { max($0, 1) } ?? max(data.count * 8, 1 << 20)
        var output = [UInt8](repeating: 0, count: capacity)
        var written = 0
        // Swift 里 compression_algorithm 是结构体，需用 rawValue 构造（0x205 = COMPRESSION_ZLIB）。
        let zlibAlgorithm = compression_algorithm(rawValue: 0x205)
        var input: [UInt8] = [0x78, 0x01] // zlib 头
        input.append(contentsOf: data)

        let status: compression_status = output.withUnsafeMutableBytes { outBuf in
            input.withUnsafeBytes { inBuf -> compression_status in
                guard let outBase = outBuf.baseAddress,
                      let inBase = inBuf.baseAddress else { return COMPRESSION_STATUS_ERROR }
                var stream = compression_stream(
                    dst_ptr: outBase.assumingMemoryBound(to: UInt8.self),
                    dst_size: capacity,
                    src_ptr: inBase.assumingMemoryBound(to: UInt8.self),
                    src_size: input.count,
                    state: nil
                )
                guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, zlibAlgorithm)
                        != COMPRESSION_STATUS_ERROR else { return COMPRESSION_STATUS_ERROR }
                defer { compression_stream_destroy(&stream) }
                // 一次性喂入全部输入、输出缓冲足够大时，一次 process 即可完成。
                let s = compression_stream_process(&stream, 0)
                if s == COMPRESSION_STATUS_OK || s == COMPRESSION_STATUS_END {
                    written = capacity - stream.dst_size
                }
                return s
            }
        }

        guard status == COMPRESSION_STATUS_OK || status == COMPRESSION_STATUS_END else { return nil }
        return Data(output.prefix(written))
    }
}

/// 提取 <w:t> 文本，遇到 <w:p> 段落结束补换行。
private final class DocxTextParser: NSObject, XMLParserDelegate {
    private(set) var text = ""
    private var isText = false
    private var captured = ""

    func parse(_ data: Data) -> Bool {
        let parser = XMLParser(data: data)
        parser.delegate = self
        return parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?, attributes: [String : String] = [:]) {
        if elementName == "w:t" { isText = true; captured = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isText { captured += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "w:t" {
            text += captured
            isText = false
        } else if elementName == "w:p" {
            text += "\n"
        }
    }
}

// MARK: - 文件分享 / 保存（导出 docx/pdf、备份导出）

/// 用系统分享面板把字节写成临时文件交给用户（存到「文件」App / 其它 App）。
/// 对应 Web 的 <a download> 触发浏览器下载——iOS 没有浏览器下载栏，这是原生等价方案。
enum FileSharing {
    static func temporaryFile(data: Data, suggestedName: String?) -> URL {
        let name = suggestedName ?? "resume"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent(name)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: url)
        return url
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - 文件选择器（导入简历 / 导入备份）

struct DocumentPicker: UIViewControllerRepresentable {
    let types: [UTType]
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}

// MARK: - 照片选择器（PhotosUI，iOS 16+）

struct PhotoPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (UIImage) -> Void
        init(onPick: @escaping (UIImage) -> Void) { self.onPick = onPick }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { image, _ in
                if let uiImage = image as? UIImage {
                    DispatchQueue.main.async { self.onPick(uiImage) }
                }
            }
        }
    }
}
