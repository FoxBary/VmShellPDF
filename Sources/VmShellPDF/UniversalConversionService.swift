import AppKit
import Foundation
import PDFKit

enum ConversionFormat: String, CaseIterable, Identifiable {
    case pdf
    case doc
    case docx
    case xls
    case xlsx
    case ppt
    case pptx
    case txt
    case odt
    case ods
    case odp
    case csv
    case rtf

    var id: String { rawValue }

    var fileExtension: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .pdf: return "PDF (.pdf)"
        case .doc: return "Word 97-2004 (.doc)"
        case .docx: return "Word (.docx)"
        case .xls: return "Excel 97-2004 (.xls)"
        case .xlsx: return "Excel (.xlsx)"
        case .ppt: return "PowerPoint 97-2004 (.ppt)"
        case .pptx: return "PowerPoint (.pptx)"
        case .txt: return "Text (.txt)"
        case .odt: return "OpenDocument Text (.odt)"
        case .ods: return "OpenDocument Sheet (.ods)"
        case .odp: return "OpenDocument Slides (.odp)"
        case .csv: return "CSV (.csv)"
        case .rtf: return "Rich Text (.rtf)"
        }
    }

    static let pickerExtensions = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt",
        "odt", "ods", "odp", "csv", "rtf"
    ]

    static func from(url: URL) -> ConversionFormat? {
        let ext = url.pathExtension.lowercased()
        return ConversionFormat(rawValue: ext)
    }
}

enum UniversalConversionError: LocalizedError {
    case unsupportedInput(String)
    case unsupportedTarget(String)
    case missingLibreOffice(String)
    case conversionFailed(String)
    case unreadableText(String)
    case cannotWrite(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedInput(let ext):
            return "Unsupported source format: \(ext)"
        case .unsupportedTarget(let ext):
            return "Unsupported target format: \(ext)"
        case .missingLibreOffice(let detail):
            return "LibreOffice is required for this conversion. \(detail)"
        case .conversionFailed(let detail):
            return detail
        case .unreadableText(let name):
            return "Cannot extract usable text from \(name)."
        case .cannotWrite(let path):
            return "Cannot write output: \(path)"
        }
    }
}

enum UniversalConversionService {
    static var engineStatus: String {
        let libreOffice = libreOfficeExecutable() == nil ? "LibreOffice: missing" : "LibreOffice: ready"
        return libreOffice
    }

    static func convert(input: URL, target: ConversionFormat, outputDirectory: URL) throws -> URL {
        guard let source = ConversionFormat.from(url: input) else {
            throw UniversalConversionError.unsupportedInput(input.pathExtension)
        }

        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        if source == target {
            let output = StorageManager.uniqueOutputURL(
                directory: outputDirectory,
                baseName: input.deletingPathExtension().lastPathComponent,
                extension: target.fileExtension
            )
            try replaceCopy(from: input, to: output)
            return output
        }

        if target == .pdf {
            return try convertToPDF(input: input, source: source, outputDirectory: outputDirectory)
        }

        if source == .pdf {
            return try convertFromPDF(input: input, target: target, outputDirectory: outputDirectory)
        }

        let bridgeDirectory = try temporaryDirectory()
        let bridgePDF = try convertToPDF(input: input, source: source, outputDirectory: bridgeDirectory)
        return try convertFromPDF(input: bridgePDF, target: target, outputDirectory: outputDirectory)
    }

    private static func convertToPDF(input: URL, source: ConversionFormat, outputDirectory: URL) throws -> URL {
        let output = StorageManager.uniqueOutputURL(
            directory: outputDirectory,
            baseName: input.deletingPathExtension().lastPathComponent,
            extension: "pdf"
        )

        if source == .pdf {
            try replaceCopy(from: input, to: output)
            return output
        }

        if let converted = try? convertWithLibreOffice(input: input, target: .pdf, outputDirectory: outputDirectory) {
            return converted
        }

        switch source {
        case .txt, .csv:
            let text = try textFromPlainFile(input)
            try writeTextPDF(text, title: input.lastPathComponent, output: output, monospaced: source == .csv)
            return output
        case .rtf:
            let text = try textFromRTF(input)
            try writeTextPDF(text, title: input.lastPathComponent, output: output)
            return output
        case .doc:
            let text = try textViaTextutil(input)
            try writeTextPDF(text, title: input.lastPathComponent, output: output)
            return output
        case .docx, .xlsx, .pptx, .odt, .ods, .odp:
            let text = try textFromStructuredArchive(input, format: source)
            try writeTextPDF(text, title: input.lastPathComponent, output: output, monospaced: source == .xlsx || source == .ods)
            return output
        case .xls, .ppt:
            throw UniversalConversionError.missingLibreOffice("Legacy .\(source.fileExtension) files need the LibreOffice import filters.")
        case .pdf:
            throw UniversalConversionError.unsupportedInput(source.fileExtension)
        }
    }

    private static func convertFromPDF(input: URL, target: ConversionFormat, outputDirectory: URL) throws -> URL {
        let output = StorageManager.uniqueOutputURL(
            directory: outputDirectory,
            baseName: input.deletingPathExtension().lastPathComponent,
            extension: target.fileExtension
        )

        if target == .pdf {
            try replaceCopy(from: input, to: output)
            return output
        }

        let pages = try pageTextsFromPDF(input)
        let text = pages.enumerated()
            .map { index, page in "Page \(index + 1)\n\(page.trimmingCharacters(in: .whitespacesAndNewlines))" }
            .joined(separator: "\n\n")

        switch target {
        case .txt:
            try text.write(to: output, atomically: true, encoding: .utf8)
            return output
        case .csv:
            try writeCSV(from: pages, output: output)
            return output
        case .rtf:
            try writeRTF(text, output: output)
            return output
        case .doc, .docx, .odt:
            let rtf = try temporaryFile(extension: "rtf")
            try writeRTF(text, output: rtf)
            try convertWithTextutil(input: rtf, target: target, output: output)
            return output
        case .xls:
            try writeExcelXML(from: pages, output: output)
            return output
        case .xlsx:
            try writeXLSX(from: pages, output: output)
            return output
        case .ods:
            try writeODS(from: pages, output: output)
            return output
        case .pptx:
            try writePPTX(from: pages, output: output)
            return output
        case .odp:
            try writeODP(from: pages, output: output)
            return output
        case .ppt:
            let pptx = try temporaryFile(extension: "pptx")
            try writePPTX(from: pages, output: pptx)
            return try convertWithLibreOffice(input: pptx, target: .ppt, outputDirectory: outputDirectory)
        case .pdf:
            try replaceCopy(from: input, to: output)
            return output
        }
    }
}

private extension UniversalConversionService {
    static func libreOfficeExecutable() -> String? {
        EngineRegistry.libreOfficeExecutable()
    }

    static func convertWithLibreOffice(input: URL, target: ConversionFormat, outputDirectory: URL) throws -> URL {
        guard let executable = libreOfficeExecutable() else {
            throw UniversalConversionError.missingLibreOffice("Install LibreOffice.app or place soffice in /opt/homebrew/bin.")
        }

        let tempOut = try temporaryDirectory()
        _ = try run(executable, [
            "--headless",
            "--convert-to",
            target.fileExtension,
            "--outdir",
            tempOut.path,
            input.path
        ])

        let expected = tempOut.appendingPathComponent(input.deletingPathExtension().lastPathComponent)
            .appendingPathExtension(target.fileExtension)
        let produced: URL
        if FileManager.default.fileExists(atPath: expected.path) {
            produced = expected
        } else {
            let matches = try FileManager.default.contentsOfDirectory(at: tempOut, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension.lowercased() == target.fileExtension.lowercased() }
            guard let first = matches.first else {
                throw UniversalConversionError.conversionFailed("LibreOffice did not produce .\(target.fileExtension) output.")
            }
            produced = first
        }

        let output = StorageManager.uniqueOutputURL(
            directory: outputDirectory,
            baseName: input.deletingPathExtension().lastPathComponent,
            extension: target.fileExtension
        )
        try replaceCopy(from: produced, to: output)
        return output
    }

    static func convertWithTextutil(input: URL, target: ConversionFormat, output: URL) throws {
        let targetName = target == .docx ? "docx" : target.fileExtension
        _ = try run("/usr/bin/textutil", ["-convert", targetName, "-output", output.path, input.path])
        guard FileManager.default.fileExists(atPath: output.path) else {
            throw UniversalConversionError.conversionFailed("textutil did not create \(output.lastPathComponent).")
        }
    }
}

private extension UniversalConversionService {
    static func pageTextsFromPDF(_ url: URL) throws -> [String] {
        guard let document = PDFDocument(url: url) else {
            throw UniversalConversionError.unsupportedInput(url.lastPathComponent)
        }
        var pages: [String] = []
        for index in 0..<document.pageCount {
            pages.append(document.page(at: index)?.string ?? "")
        }
        if pages.isEmpty {
            pages = [document.string ?? ""]
        }
        return pages
    }

    static func textFromPlainFile(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        throw UniversalConversionError.unreadableText(url.lastPathComponent)
    }

    static func textFromRTF(_ url: URL) throws -> String {
        let attributed = try NSAttributedString(
            url: url,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
        return attributed.string
    }

    static func textViaTextutil(_ url: URL) throws -> String {
        let output = try temporaryFile(extension: "txt")
        _ = try run("/usr/bin/textutil", ["-convert", "txt", "-output", output.path, url.path])
        return try textFromPlainFile(output)
    }

    static func textFromStructuredArchive(_ url: URL, format: ConversionFormat) throws -> String {
        let entries = try run("/usr/bin/unzip", ["-Z1", url.path])
            .split(separator: "\n")
            .map(String.init)

        let selected: [String]
        switch format {
        case .docx:
            selected = entries.filter { $0 == "word/document.xml" || $0.hasPrefix("word/header") || $0.hasPrefix("word/footer") }
        case .xlsx:
            selected = entries.filter { $0 == "xl/sharedStrings.xml" || $0.hasPrefix("xl/worksheets/") }
        case .pptx:
            selected = entries.filter { $0.hasPrefix("ppt/slides/") && $0.hasSuffix(".xml") }
        case .odt, .ods, .odp:
            selected = entries.filter { $0 == "content.xml" || $0.hasSuffix("/content.xml") }
        default:
            selected = []
        }

        var chunks: [String] = []
        for entry in selected {
            if let xml = try? run("/usr/bin/unzip", ["-p", url.path, entry]), !xml.isEmpty {
                chunks.append(plainTextFromXML(xml))
            }
        }

        let text = chunks.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw UniversalConversionError.unreadableText(url.lastPathComponent)
        }
        return text
    }

    static func plainTextFromXML(_ xml: String) -> String {
        var text = xml
        let breakTags = [
            "</w:p>", "</a:p>", "</text:p>", "</text:h>", "</table:table-row>",
            "<w:tab/>", "<text:tab/>", "<a:br/>", "<w:br/>"
        ]
        for tag in breakTags {
            text = text.replacingOccurrences(of: tag, with: "\n")
        }
        text = text.replacingOccurrences(of: #"(?s)<[^>]+>"#, with: " ", options: .regularExpression)
        text = decodeXML(text)
        text = text.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n[ \t]+"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeXML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}

private extension UniversalConversionService {
    static func writeTextPDF(_ text: String, title: String, output: URL, monospaced: Bool = false) throws {
        let document = PDFDocument()
        let pageSize = NSSize(width: 612, height: 792)
        let margin: CGFloat = 54
        let font = monospaced ? NSFont.monospacedSystemFont(ofSize: 12, weight: .regular) : NSFont.systemFont(ofSize: 12)
        let titleFont = NSFont.systemFont(ofSize: 18, weight: .semibold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black,
            .paragraphStyle: paragraph
        ]
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: NSColor.black
        ]

        let wrappedLines = wrap(text, maxCharacters: monospaced ? 78 : 92)
        let linesPerPage = 46
        var offset = 0
        var pageIndex = 0

        repeat {
            let image = NSImage(size: pageSize)
            image.lockFocus()
            NSColor.white.setFill()
            NSRect(origin: .zero, size: pageSize).fill()

            if pageIndex == 0 {
                NSString(string: title).draw(
                    in: NSRect(x: margin, y: pageSize.height - margin - 26, width: pageSize.width - margin * 2, height: 28),
                    withAttributes: titleAttributes
                )
            }

            let startY = pageIndex == 0 ? pageSize.height - margin - 60 : pageSize.height - margin
            let end = min(offset + linesPerPage, wrappedLines.count)
            var y = startY
            for line in wrappedLines[offset..<end] {
                NSString(string: line).draw(
                    in: NSRect(x: margin, y: y, width: pageSize.width - margin * 2, height: 16),
                    withAttributes: bodyAttributes
                )
                y -= 16
            }

            image.unlockFocus()
            if let page = PDFPage(image: image) {
                document.insert(page, at: document.pageCount)
            }
            offset = end
            pageIndex += 1
        } while offset < wrappedLines.count

        guard document.write(to: output) else {
            throw UniversalConversionError.cannotWrite(output.path)
        }
    }

    static func wrap(_ text: String, maxCharacters: Int) -> [String] {
        let rawLines = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        var lines: [String] = []
        for rawLine in rawLines {
            var line = String(rawLine)
            if line.isEmpty {
                lines.append("")
                continue
            }
            while line.count > maxCharacters {
                let index = line.index(line.startIndex, offsetBy: maxCharacters)
                lines.append(String(line[..<index]))
                line = String(line[index...])
            }
            lines.append(line)
        }
        return lines.isEmpty ? [""] : lines
    }

    static func writeRTF(_ text: String, output: URL) throws {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "{", with: "\\{")
            .replacingOccurrences(of: "}", with: "\\}")
            .replacingOccurrences(of: "\n", with: "\\par\n")
        let rtf = "{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0 Helvetica;}}\\fs24\n\(escaped)\n}"
        try rtf.write(to: output, atomically: true, encoding: .utf8)
    }

    static func writeCSV(from pages: [String], output: URL) throws {
        var rows = ["Page,Line,Text"]
        for (pageIndex, page) in pages.enumerated() {
            let lines = page.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            for (lineIndex, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rows.append([String(pageIndex + 1), String(lineIndex + 1), line].map(csvCell).joined(separator: ","))
            }
        }
        try rows.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
    }

    static func csvCell(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}

private extension UniversalConversionService {
    static func writeExcelXML(from pages: [String], output: URL) throws {
        let rows = spreadsheetRows(from: pages)
        let cells = rows.map { row in
            "<Row>" + row.map { "<Cell><Data ss:Type=\"String\">\(Self.xml($0))</Data></Cell>" }.joined() + "</Row>"
        }.joined(separator: "\n")
        let xml = """
        <?xml version="1.0"?>
        <?mso-application progid="Excel.Sheet"?>
        <Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet"
         xmlns:o="urn:schemas-microsoft-com:office:office"
         xmlns:x="urn:schemas-microsoft-com:office:excel"
         xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">
          <Worksheet ss:Name="VmShellPDF">
            <Table>
              \(cells)
            </Table>
          </Worksheet>
        </Workbook>
        """
        try xml.write(to: output, atomically: true, encoding: .utf8)
    }

    static func writeXLSX(from pages: [String], output: URL) throws {
        let dir = try temporaryDirectory()
        try write("[Content_Types].xml", in: dir, text: xlsxContentTypes)
        try write("_rels/.rels", in: dir, text: packageRelationships("http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument", "xl/workbook.xml"))
        try write("xl/workbook.xml", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets><sheet name="VmShellPDF" sheetId="1" r:id="rId1"/></sheets>
        </workbook>
        """)
        try write("xl/_rels/workbook.xml.rels", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
        </Relationships>
        """)
        try write("xl/worksheets/sheet1.xml", in: dir, text: xlsxSheetXML(rows: spreadsheetRows(from: pages)))
        try writeDocProps(in: dir, app: "VmShellPDF", title: "PDF export")
        try zip(directory: dir, output: output)
    }

    static func spreadsheetRows(from pages: [String]) -> [[String]] {
        var rows = [["Page", "Line", "Text"]]
        for (pageIndex, page) in pages.enumerated() {
            let lines = page.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            for (lineIndex, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rows.append([String(pageIndex + 1), String(lineIndex + 1), line])
            }
        }
        return rows
    }

    static func xlsxSheetXML(rows: [[String]]) -> String {
        let rowXML = rows.enumerated().map { rowIndex, row in
            let cells = row.enumerated().map { columnIndex, value in
                let ref = "\(columnName(columnIndex + 1))\(rowIndex + 1)"
                return "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(Self.xml(value))</t></is></c>"
            }.joined()
            return "<row r=\"\(rowIndex + 1)\">\(cells)</row>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <sheetData>
            \(rowXML)
          </sheetData>
        </worksheet>
        """
    }

    static var xlsxContentTypes: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
          <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
        </Types>
        """
    }
}

private extension UniversalConversionService {
    static func writeODS(from pages: [String], output: URL) throws {
        let rows = spreadsheetRows(from: pages).map { row in
            "<table:table-row>" + row.map { "<table:table-cell office:value-type=\"string\"><text:p>\(Self.xml($0))</text:p></table:table-cell>" }.joined() + "</table:table-row>"
        }.joined(separator: "\n")
        let content = odfDocumentContent(body: """
        <office:spreadsheet>
          <table:table table:name="VmShellPDF">
            \(rows)
          </table:table>
        </office:spreadsheet>
        """)
        try writeODF(output: output, mime: "application/vnd.oasis.opendocument.spreadsheet", content: content)
    }

    static func writeODT(text: String, output: URL) throws {
        let paragraphs = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { "<text:p>\(Self.xml(String($0)))</text:p>" }
            .joined(separator: "\n")
        let content = odfDocumentContent(body: "<office:text>\(paragraphs)</office:text>")
        try writeODF(output: output, mime: "application/vnd.oasis.opendocument.text", content: content)
    }

    static func writeODP(from pages: [String], output: URL) throws {
        let slides = pages.enumerated().map { index, text in
            """
            <draw:page draw:name="Page \(index + 1)" draw:style-name="dp1" draw:master-page-name="Default">
              <draw:frame draw:style-name="gr1" draw:x="1cm" draw:y="1cm" draw:width="24cm" draw:height="16cm">
                <draw:text-box>
                  <text:p>\(Self.xml(text.prefix(4000).description))</text:p>
                </draw:text-box>
              </draw:frame>
            </draw:page>
            """
        }.joined(separator: "\n")
        let content = odfDocumentContent(body: "<office:presentation>\(slides)</office:presentation>")
        try writeODF(output: output, mime: "application/vnd.oasis.opendocument.presentation", content: content)
    }

    static func odfDocumentContent(body: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <office:document-content
          xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
          xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"
          xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"
          xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0"
          xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0"
          office:version="1.3">
          <office:automatic-styles/>
          <office:body>
            \(body)
          </office:body>
        </office:document-content>
        """
    }

    static func writeODF(output: URL, mime: String, content: String) throws {
        let dir = try temporaryDirectory()
        try write("mimetype", in: dir, text: mime)
        try write("content.xml", in: dir, text: content)
        try write("styles.xml", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8"?>
        <office:document-styles xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" office:version="1.3"/>
        """)
        try write("META-INF/manifest.xml", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.3">
          <manifest:file-entry manifest:full-path="/" manifest:media-type="\(mime)"/>
          <manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>
          <manifest:file-entry manifest:full-path="styles.xml" manifest:media-type="text/xml"/>
        </manifest:manifest>
        """)
        try zipODF(directory: dir, output: output)
    }
}

private extension UniversalConversionService {
    static func writePPTX(from pages: [String], output: URL) throws {
        let dir = try temporaryDirectory()
        try write("[Content_Types].xml", in: dir, text: pptxContentTypes(slideCount: max(1, pages.count)))
        try write("_rels/.rels", in: dir, text: packageRelationships("http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument", "ppt/presentation.xml"))
        try write("ppt/presentation.xml", in: dir, text: pptxPresentationXML(slideCount: max(1, pages.count)))
        try write("ppt/_rels/presentation.xml.rels", in: dir, text: pptxPresentationRels(slideCount: max(1, pages.count)))
        try write("ppt/slideMasters/slideMaster1.xml", in: dir, text: pptxSlideMaster)
        try write("ppt/slideMasters/_rels/slideMaster1.xml.rels", in: dir, text: pptxSlideMasterRels)
        try write("ppt/slideLayouts/slideLayout1.xml", in: dir, text: pptxSlideLayout)
        try write("ppt/theme/theme1.xml", in: dir, text: pptxTheme)
        let actualPages = pages.isEmpty ? [""] : pages
        for (index, page) in actualPages.enumerated() {
            try write("ppt/slides/slide\(index + 1).xml", in: dir, text: pptxSlideXML(number: index + 1, text: page))
            try write("ppt/slides/_rels/slide\(index + 1).xml.rels", in: dir, text: """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
            </Relationships>
            """)
        }
        try writeDocProps(in: dir, app: "VmShellPDF", title: "PDF export")
        try zip(directory: dir, output: output)
    }

    static func pptxSlideXML(number: Int, text: String) -> String {
        let safe = Self.xml(text.prefix(3200).description)
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <p:cSld>
            <p:spTree>
              <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
              <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="457200" y="274320"/><a:ext cx="8229600" cy="640080"/></a:xfrm></p:spPr>
                <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="3200" b="1"/><a:t>Page \(number)</a:t></a:r></a:p></p:txBody>
              </p:sp>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="3" name="Body"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="457200" y="1005840"/><a:ext cx="8229600" cy="5486400"/></a:xfrm></p:spPr>
                <p:txBody><a:bodyPr wrap="square"/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="1800"/><a:t>\(safe)</a:t></a:r></a:p></p:txBody>
              </p:sp>
            </p:spTree>
          </p:cSld>
          <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
        </p:sld>
        """
    }

    static func pptxPresentationXML(slideCount: Int) -> String {
        let slideIds = (1...slideCount).map { "<p:sldId id=\"\(255 + $0)\" r:id=\"rId\($0)\"/>" }.joined()
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rIdMaster"/></p:sldMasterIdLst>
          <p:sldIdLst>\(slideIds)</p:sldIdLst>
          <p:sldSz cx="9144000" cy="6858000" type="screen4x3"/>
          <p:notesSz cx="6858000" cy="9144000"/>
        </p:presentation>
        """
    }

    static func pptxPresentationRels(slideCount: Int) -> String {
        let slides = (1...slideCount).map {
            "<Relationship Id=\"rId\($0)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide\" Target=\"slides/slide\($0).xml\"/>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          \(slides)
          <Relationship Id="rIdMaster" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>
        </Relationships>
        """
    }

    static func pptxContentTypes(slideCount: Int) -> String {
        let slides = (1...slideCount).map {
            "<Override PartName=\"/ppt/slides/slide\($0).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.slide+xml\"/>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
          <Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
          <Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
          <Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
          \(slides)
          <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
          <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
        </Types>
        """
    }

    static var pptxSlideMaster: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>
          <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
          <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
        </p:sldMaster>
        """
    }

    static var pptxSlideMasterRels: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
        </Relationships>
        """
    }

    static var pptxSlideLayout: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1">
          <p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>
          <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
        </p:sldLayout>
        """
    }

    static var pptxTheme: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="VmShellPDF">
          <a:themeElements>
            <a:clrScheme name="VmShellPDF"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="1F1F1F"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2><a:accent1><a:srgbClr val="C8191E"/></a:accent1><a:accent2><a:srgbClr val="0B6F8F"/></a:accent2><a:accent3><a:srgbClr val="2F7D4B"/></a:accent3><a:accent4><a:srgbClr val="8064A2"/></a:accent4><a:accent5><a:srgbClr val="4BACC6"/></a:accent5><a:accent6><a:srgbClr val="F79646"/></a:accent6><a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme>
            <a:fontScheme name="VmShellPDF"><a:majorFont><a:latin typeface="Helvetica"/></a:majorFont><a:minorFont><a:latin typeface="Helvetica"/></a:minorFont></a:fontScheme>
            <a:fmtScheme name="VmShellPDF"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>
          </a:themeElements>
        </a:theme>
        """
    }
}

private extension UniversalConversionService {
    static func packageRelationships(_ type: String, _ target: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="\(type)" Target="\(target)"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
          <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
        </Relationships>
        """
    }

    static func writeDocProps(in dir: URL, app: String, title: String) throws {
        try write("docProps/core.xml", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
          <dc:title>\(Self.xml(title))</dc:title>
          <dc:creator>VmShellPDF</dc:creator>
        </cp:coreProperties>
        """)
        try write("docProps/app.xml", in: dir, text: """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
          <Application>\(Self.xml(app))</Application>
        </Properties>
        """)
    }

    static func columnName(_ column: Int) -> String {
        var column = column
        var result = ""
        while column > 0 {
            let remainder = (column - 1) % 26
            result = String(UnicodeScalar(65 + remainder)!) + result
            column = (column - 1) / 26
        }
        return result
    }

    static func xml(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    static func write(_ relativePath: String, in directory: URL, text: String) throws {
        let url = directory.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func zip(directory: URL, output: URL) throws {
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.removeItem(at: output)
        }
        _ = try run("/usr/bin/zip", ["-qr", output.path, "."], currentDirectory: directory)
    }

    static func zipODF(directory: URL, output: URL) throws {
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.removeItem(at: output)
        }
        _ = try run("/usr/bin/zip", ["-X", "-0", output.path, "mimetype"], currentDirectory: directory)
        _ = try run("/usr/bin/zip", ["-X", "-r", output.path, "content.xml", "styles.xml", "META-INF"], currentDirectory: directory)
    }

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VmShellPDF-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func temporaryFile(extension ext: String) throws -> URL {
        let dir = try temporaryDirectory()
        return dir.appendingPathComponent("temporary.\(ext)")
    }

    static func replaceCopy(from source: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    static func run(_ executable: String, _ arguments: [String], currentDirectory: URL? = nil) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = currentDirectory
        var environment = ProcessInfo.processInfo.environment
        var pathParts: [String] = []
        if let engines = EngineRegistry.bundledEnginesDirectory {
            pathParts.append(engines.appendingPathComponent("bin").path)
            pathParts.append(engines.appendingPathComponent("python-venv/bin").path)
            pathParts.append(engines.appendingPathComponent("LibreOffice/Contents/MacOS").path)
        }
        pathParts.append(contentsOf: [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ])
        if let existing = environment["PATH"], !existing.isEmpty {
            pathParts.append(existing)
        }
        environment["PATH"] = pathParts.joined(separator: ":")
        process.environment = environment

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        process.waitUntilExit()

        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let error = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            throw UniversalConversionError.conversionFailed((error.isEmpty ? output : error).trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return output
    }

}
