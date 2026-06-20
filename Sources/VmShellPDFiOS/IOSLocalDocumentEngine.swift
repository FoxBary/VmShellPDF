import CoreXLSX
import CoreText
import CryptoOffice
import Foundation
import PDFKit
import SwiftDocX
import UIKit
import ZIPFoundation
import xlsxwriter

enum IOSLocalDocumentEngine {
    static func convert(_ input: URL, sourceFormat: IOSDocumentFormat, settings: IOSRunSettings) throws -> URL {
        if sourceFormat == settings.targetFormat {
            return try copy(input, targetFormat: settings.targetFormat, suffix: "copy", settings: settings)
        }

        let text = try extractText(from: input, format: sourceFormat, settings: settings)
        let rows = rowsFromText(text)

        switch settings.targetFormat {
        case .pdf:
            return try writePDF(text, source: input, suffix: "converted", settings: settings)
        case .txt:
            return try writeText(text, source: input, ext: "txt", suffix: "text", settings: settings)
        case .csv:
            return try writeText(csv(rows), source: input, ext: "csv", suffix: "table", settings: settings)
        case .rtf:
            return try writeRTF(text, source: input, ext: "rtf", suffix: "richtext", settings: settings)
        case .doc:
            return try writeRTF(text, source: input, ext: "doc", suffix: "word-compatible", settings: settings)
        case .docx:
            return try writeDOCX(text, source: input, settings: settings)
        case .xls:
            return try writeLegacyXLS(rows, source: input, settings: settings)
        case .xlsx:
            return try writeXLSX(rows, source: input, settings: settings)
        case .ppt:
            return try writeLegacyPPT(text, source: input, settings: settings)
        case .pptx:
            return try writePPTX(text, source: input, settings: settings)
        case .odt:
            return try writeODF(text: text, rows: rows, source: input, type: .text, settings: settings)
        case .ods:
            return try writeODF(text: text, rows: rows, source: input, type: .sheet, settings: settings)
        case .odp:
            return try writeODF(text: text, rows: rows, source: input, type: .presentation, settings: settings)
        }
    }

    static func archivalPDF(_ files: [URL], settings: IOSRunSettings) throws -> IOSRunResult {
        let outputs = try files.map { input in
            let format = IOSDocumentFormat.from(input)
            let pdfInput = format == .pdf ? input : try convert(input, sourceFormat: format, settings: IOSRunSettings(
                targetFormat: .pdf,
                compressionPreset: .archive,
                watermarkText: settings.watermarkText,
                redactionTerms: settings.redactionTerms,
                batesPrefix: settings.batesPrefix,
                useICloudOutput: settings.useICloudOutput,
                officePassword: settings.officePassword
            ))
            return try flattenPDF(pdfInput, settings: settings)
        }
        return IOSRunResult(outputs: outputs, report: "Generated locally with the bundled iOS archival PDF engine.")
    }

    private enum ODFType {
        case text
        case sheet
        case presentation

        var ext: String {
            switch self {
            case .text: "odt"
            case .sheet: "ods"
            case .presentation: "odp"
            }
        }

        var mimeType: String {
            switch self {
            case .text: "application/vnd.oasis.opendocument.text"
            case .sheet: "application/vnd.oasis.opendocument.spreadsheet"
            case .presentation: "application/vnd.oasis.opendocument.presentation"
            }
        }

        var officeClass: String {
            switch self {
            case .text: "text"
            case .sheet: "spreadsheet"
            case .presentation: "presentation"
            }
        }
    }

    private static func extractText(from url: URL, format: IOSDocumentFormat, settings: IOSRunSettings) throws -> String {
        let sourceURL = try materializedInputURL(url, format: format, settings: settings)
        switch format {
        case .pdf:
            return try extractPDFText(sourceURL)
        case .txt, .csv:
            return try readString(sourceURL)
        case .rtf:
            let data = try Data(contentsOf: sourceURL)
            return try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil).string
        case .docx:
            return try extractDOCXText(sourceURL)
        case .xlsx:
            return try extractXLSXText(sourceURL)
        case .pptx:
            return try extractArchiveText(sourceURL) { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
        case .odt, .ods, .odp:
            return try extractArchiveText(sourceURL) { $0 == "content.xml" }
        case .doc, .xls, .ppt:
            return try extractLegacyBinaryText(sourceURL)
        }
    }

    private static func extractPDFText(_ url: URL) throws -> String {
        _ = try PDFiumBootstrap.pageCount(for: url, password: nil)
        guard let document = PDFDocument(url: url) else { throw IOSAppError.invalidPDF }
        var text = ""
        for index in 0..<document.pageCount {
            text += document.page(at: index)?.string ?? ""
            text += "\n\n"
        }
        return cleanedText(text)
    }

    private static func extractArchiveText(_ url: URL, include: (String) -> Bool) throws -> String {
        let archive = try Archive(url: url, accessMode: .read)
        var parts: [String] = []
        for entry in archive where include(entry.path) {
            var data = Data()
            _ = try archive.extract(entry) { chunk in
                data.append(chunk)
            }
            if let xml = String(data: data, encoding: .utf8) {
                parts.append(xmlText(xml))
            }
        }
        let text = cleanedText(parts.joined(separator: "\n"))
        if text.isEmpty { throw IOSAppError.localEngineFailed("The local iOS document engine could not extract text from \(url.lastPathComponent).") }
        return text
    }

    private static func extractDOCXText(_ url: URL) throws -> String {
        return try extractArchiveText(url) { $0 == "word/document.xml" }
    }

    private static func extractXLSXText(_ url: URL) throws -> String {
        guard let file = XLSXFile(filepath: url.path) else {
            throw IOSAppError.localEngineFailed("The local iOS spreadsheet engine could not open \(url.lastPathComponent).")
        }

        var rows: [String] = []
        let sharedStrings = try file.parseSharedStrings()

        for workbook in try file.parseWorkbooks() {
            for (name, path) in try file.parseWorksheetPathsAndNames(workbook: workbook) {
                if let name, !name.isEmpty {
                    rows.append("[\(name)]")
                }
                let worksheet = try file.parseWorksheet(at: path)
                for row in worksheet.data?.rows ?? [] {
                    let values = row.cells.compactMap { cellValue($0, sharedStrings: sharedStrings) }
                    if !values.isEmpty {
                        rows.append(values.joined(separator: "\t"))
                    }
                }
            }
        }

        let text = cleanedText(rows.joined(separator: "\n"))
        if text.isEmpty {
            throw IOSAppError.localEngineFailed("The local iOS spreadsheet engine could not extract text from \(url.lastPathComponent).")
        }
        return text
    }

    private static func extractLegacyBinaryText(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let mapped = data.map { byte -> UInt8 in
            if byte == 9 || byte == 10 || byte == 13 || (32...126).contains(byte) {
                return byte
            }
            return 32
        }
        let text = cleanedText(String(decoding: mapped, as: UTF8.self))
        if text.isEmpty { throw IOSAppError.localEngineFailed("The legacy binary Office file did not contain extractable text.") }
        return text
    }

    private static func readString(_ url: URL) throws -> String {
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            return utf8
        }
        if let utf16 = try? String(contentsOf: url, encoding: .utf16) {
            return utf16
        }
        return String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    private static func writeText(_ text: String, source: URL, ext: String, suffix: String, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: ext, suffix: suffix, useICloud: settings.useICloudOutput)
        try text.write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    private static func writeRTF(_ text: String, source: URL, ext: String, suffix: String, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: ext, suffix: suffix, useICloud: settings.useICloudOutput)
        let attributed = NSAttributedString(string: text, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body),
            .foregroundColor: UIColor.label
        ])
        let data = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        try data.write(to: output, options: .atomic)
        return output
    }

    private static func writePDF(_ text: String, source: URL, suffix: String, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: "pdf", suffix: suffix, useICloud: settings.useICloudOutput)
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator as String: "VmShellPDF iOS Local Engine",
            kCGPDFContextTitle as String: source.deletingPathExtension().lastPathComponent
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let attributed = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor.label
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        try renderer.writePDF(to: output) { context in
            var range = CFRange(location: 0, length: 0)
            repeat {
                context.beginPage()
                let path = CGMutablePath()
                path.addRect(pageRect.insetBy(dx: 44, dy: 50))
                let frame = CTFramesetterCreateFrame(framesetter, range, path, nil)
                CTFrameDraw(frame, context.cgContext)
                let visible = CTFrameGetVisibleStringRange(frame)
                if visible.length == 0 { break }
                range.location += visible.length
            } while range.location < attributed.length
        }
        return output
    }

    private static func flattenPDF(_ input: URL, settings: IOSRunSettings) throws -> URL {
        guard let document = PDFDocument(url: input), document.pageCount > 0, let first = document.page(at: 0) else {
            throw IOSAppError.invalidPDF
        }
        let rect = normalized(first.bounds(for: .mediaBox))
        let output = try IOSFileAccess.outputURL(for: input, targetExtension: "pdf", suffix: "archival", useICloud: settings.useICloudOutput)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator as String: "VmShellPDF iOS Local Archival Engine",
            kCGPDFContextTitle as String: input.deletingPathExtension().lastPathComponent
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: rect, format: format)
        try renderer.writePDF(to: output) { context in
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                context.beginPage()
                UIColor.white.setFill()
                context.fill(rect)
                context.cgContext.saveGState()
                context.cgContext.translateBy(x: 0, y: rect.height)
                context.cgContext.scaleBy(x: 1, y: -1)
                page.draw(with: .mediaBox, to: context.cgContext)
                context.cgContext.restoreGState()
            }
        }
        return output
    }

    private static func writeDOCX(_ text: String, source: URL, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: "docx", suffix: "converted", useICloud: settings.useICloudOutput)
        let document = Document()
        document.properties = DocumentProperties(
            title: source.deletingPathExtension().lastPathComponent,
            subject: "VmShellPDF Conversion",
            author: "VmShellPDF",
            keywords: "VmShellPDF,PDF,Word,Conversion",
            description: "Generated by VmShellPDF on iOS",
            language: Locale.preferredLanguages.first
        )
        document.addHeading1(source.deletingPathExtension().lastPathComponent)
        for paragraph in text.components(separatedBy: .newlines) {
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                _ = document.addParagraph()
            } else {
                document.addParagraph(trimmed)
            }
        }
        try document.write(to: output)
        return output
    }

    private static func writeXLSX(_ rows: [[String]], source: URL, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: "xlsx", suffix: "converted", useICloud: settings.useICloudOutput)
        let workbook = Workbook(name: output.path)
        let worksheet = workbook.addWorksheet(name: "Sheet1")
        for (rowIndex, row) in rows.enumerated() {
            worksheet.write(row, row: rowIndex)
        }
        workbook.close()
        return output
    }

    private static func writePPTX(_ text: String, source: URL, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: "pptx", suffix: "converted", useICloud: settings.useICloudOutput)
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let title = xmlEscape(lines.first ?? source.deletingPathExtension().lastPathComponent)
        let body = xmlEscape(lines.dropFirst().prefix(12).joined(separator: "\n"))
        try writeZip(entries: [
            ("[Content_Types].xml", """
            <?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/></Types>
            """),
            ("_rels/.rels", """
            <?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>
            """),
            ("ppt/presentation.xml", """
            <?xml version="1.0" encoding="UTF-8"?><p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst><p:sldSz cx="9144000" cy="5143500" type="screen16x9"/></p:presentation>
            """),
            ("ppt/_rels/presentation.xml.rels", """
            <?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/></Relationships>
            """),
            ("ppt/slides/slide1.xml", """
            <?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/><p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="685800" y="457200"/><a:ext cx="7772400" cy="685800"/></a:xfrm></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>\(title)</a:t></a:r></a:p></p:txBody></p:sp><p:sp><p:nvSpPr><p:cNvPr id="3" name="Body"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="685800" y="1371600"/><a:ext cx="7772400" cy="2743200"/></a:xfrm></p:spPr><p:txBody><a:bodyPr wrap="square"/><a:lstStyle/><a:p><a:r><a:t>\(body)</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>
            """)
        ], to: output)
        return output
    }

    private static func writeODF(text: String, rows: [[String]], source: URL, type: ODFType, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: source, targetExtension: type.ext, suffix: "converted", useICloud: settings.useICloudOutput)
        let body: String
        switch type {
        case .text:
            body = text.components(separatedBy: .newlines).map { "<text:p>\(xmlEscape($0))</text:p>" }.joined()
        case .sheet:
            body = "<table:table table:name=\"Sheet1\">" + rows.map { row in
                "<table:table-row>" + row.map { "<table:table-cell office:value-type=\"string\"><text:p>\(xmlEscape($0))</text:p></table:table-cell>" }.joined() + "</table:table-row>"
            }.joined() + "</table:table>"
        case .presentation:
            let paragraphs = text.components(separatedBy: .newlines).prefix(10).map { "<text:p>\(xmlEscape($0))</text:p>" }.joined()
            body = "<draw:page draw:name=\"Slide 1\"><draw:frame draw:x=\"1cm\" draw:y=\"1cm\" draw:width=\"24cm\" draw:height=\"12cm\"><draw:text-box>\(paragraphs)</draw:text-box></draw:frame></draw:page>"
        }
        let content = """
        <?xml version="1.0" encoding="UTF-8"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" office:version="1.3"><office:body><office:\(type.officeClass)>\(body)</office:\(type.officeClass)></office:body></office:document-content>
        """
        try writeZip(entries: [
            ("mimetype", type.mimeType),
            ("META-INF/manifest.xml", """
            <?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3"><manifest:file-entry manifest:full-path="/" manifest:media-type="\(type.mimeType)"/><manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>
            """),
            ("content.xml", content)
        ], to: output)
        return output
    }

    private static func writeLegacyXLS(_ rows: [[String]], source: URL, settings: IOSRunSettings) throws -> URL {
        let body = rows.map { row in
            "<tr>" + row.map { "<td>\(htmlEscape($0))</td>" }.joined() + "</tr>"
        }.joined()
        let html = "<html><head><meta charset=\"utf-8\"></head><body><table>\(body)</table></body></html>"
        return try writeText(html, source: source, ext: "xls", suffix: "excel-compatible", settings: settings)
    }

    private static func writeLegacyPPT(_ text: String, source: URL, settings: IOSRunSettings) throws -> URL {
        let html = "<html><head><meta charset=\"utf-8\"><title>VmShellPDF</title></head><body><h1>\(htmlEscape(source.deletingPathExtension().lastPathComponent))</h1><pre>\(htmlEscape(text))</pre></body></html>"
        return try writeText(html, source: source, ext: "ppt", suffix: "powerpoint-compatible", settings: settings)
    }

    private static func copy(_ input: URL, targetFormat: IOSDocumentFormat, suffix: String, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: input, targetExtension: targetFormat.shortName, suffix: suffix, useICloud: settings.useICloudOutput)
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.removeItem(at: output)
        }
        try FileManager.default.copyItem(at: input, to: output)
        return output
    }

    private static func writeZip(entries: [(String, String)], to output: URL) throws {
        let dataEntries = entries.map { ($0.0, Data($0.1.utf8)) }
        try writeZip(entries: dataEntries, to: output)
    }

    private static func writeZip(entries: [(String, Data)], to output: URL) throws {
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.removeItem(at: output)
        }
        let archive = try Archive(url: output, accessMode: .create)
        for (path, data) in entries {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), bufferSize: 32_768) { position, size in
                let start = Int(position)
                let end = min(start + size, data.count)
                return data.subdata(in: start..<end)
            }
        }
    }

    private static func rowsFromText(_ text: String) -> [[String]] {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let rows = lines.map { line -> [String] in
            if line.contains(",") { return line.split(separator: ",", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) } }
            if line.contains("\t") { return line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
            return line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        }
        return rows.isEmpty ? [[""]] : rows
    }

    private static func csv(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { value in
                let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
                return value.contains(",") || value.contains("\"") || value.contains("\n") ? "\"\(escaped)\"" : escaped
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }

    private static func xmlText(_ xml: String) -> String {
        var text = xml
        let blockTags = ["</w:p>", "</a:p>", "</text:p>", "</table:table-row>", "</row>", "</p>"]
        for tag in blockTags {
            text = text.replacingOccurrences(of: tag, with: "\n")
        }
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        return cleanedText(xmlUnescape(text))
    }

    private static func cleanedText(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func normalized(_ rect: CGRect) -> CGRect {
        CGRect(x: 0, y: 0, width: max(1, rect.width), height: max(1, rect.height))
    }

    private static func xmlEscape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func xmlUnescape(_ text: String) -> String {
        text.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func htmlEscape(_ text: String) -> String {
        xmlEscape(text).replacingOccurrences(of: "\n", with: "<br>")
    }

    private static func cellValue(_ cell: CoreXLSX.Cell, sharedStrings: SharedStrings?) -> String? {
        if let sharedStrings, let text = cell.stringValue(sharedStrings) {
            return text
        }
        if let inline = cell.inlineString?.text {
            return inline
        }
        if let value = cell.value, !value.isEmpty {
            return value
        }
        return nil
    }

    private static func materializedInputURL(_ url: URL, format: IOSDocumentFormat, settings: IOSRunSettings) throws -> URL {
        guard let password = settings.officePassword?.trimmingCharacters(in: .whitespacesAndNewlines), !password.isEmpty else {
            return url
        }
        guard [.docx, .xlsx, .pptx].contains(format) else {
            return url
        }

        do {
            let encrypted = try CryptoOfficeFile(path: url.path)
            let decryptedData = try encrypted.decrypt(password: password)
            let output = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let fileURL = output.appendingPathComponent(url.lastPathComponent)
            try decryptedData.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return url
        }
    }
}
