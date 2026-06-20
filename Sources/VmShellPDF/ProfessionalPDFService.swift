import AppKit
import Foundation
import PDFKit

enum ProfessionalPDFError: LocalizedError {
    case missingEngine(String)
    case processFailed(String)
    case cannotCreateOutput(URL)
    case cannotOpen(URL)
    case noSearchMatches
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .missingEngine(let message), .processFailed(let message), .unsupported(let message):
            return message
        case .cannotCreateOutput(let url):
            return "Cannot create \(url.lastPathComponent)."
        case .cannotOpen(let url):
            return "Cannot open \(url.lastPathComponent)."
        case .noSearchMatches:
            return "No text matches were found for redaction."
        }
    }
}

enum PDFCompressionPreset: String, CaseIterable, Identifiable {
    case screen
    case print
    case archive

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .screen: return "Screen"
        case .print: return "Print"
        case .archive: return "Archive"
        }
    }

    var ghostscriptSetting: String {
        switch self {
        case .screen: return "/screen"
        case .print: return "/printer"
        case .archive: return "/prepress"
        }
    }
}

enum TableOutputFormat: String, CaseIterable, Identifiable {
    case csv
    case xlsx

    var id: String { rawValue }
}

struct StampOptions {
    var watermark: String
    var header: String
    var footer: String
    var includePageNumbers: Bool
    var batesPrefix: String
    var batesStart: Int
}

enum ProfessionalPDFService {
    static func ocrSearchablePDF(
        input: URL,
        outputDirectory: URL,
        languages: String = "eng+chi_sim+chi_tra",
        deskew: Bool = true,
        clean: Bool = true
    ) throws -> URL {
        let ocrmypdf = try EngineRegistry.require("ocrmypdf", installHint: "Install OCRmyPDF, Tesseract, and Chinese language packs.")
        _ = try EngineRegistry.require("tesseract", installHint: "Install Tesseract OCR.")
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-ocr", extension: "pdf")
        var arguments = ["--language", languages, "--skip-text", "--optimize", "3"]
        if deskew { arguments.append("--deskew") }
        if clean { arguments.append("--clean") }
        arguments += [input.path, output.path]
        try ProcessRunner.run(ocrmypdf, arguments)
        return output
    }

    static func compress(input: URL, preset: PDFCompressionPreset, outputDirectory: URL) throws -> URL {
        let gs = try EngineRegistry.require("gs", installHint: "Install Ghostscript.")
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-\(preset.rawValue)", extension: "pdf")
        try ProcessRunner.run(gs, [
            "-sDEVICE=pdfwrite",
            "-dCompatibilityLevel=1.7",
            "-dPDFSETTINGS=\(preset.ghostscriptSetting)",
            "-dNOPAUSE",
            "-dQUIET",
            "-dBATCH",
            "-sOutputFile=\(output.path)",
            input.path
        ])
        return output
    }

    static func makePDFA(input: URL, outputDirectory: URL) throws -> URL {
        let ocrmypdf = try EngineRegistry.require("ocrmypdf", installHint: "Install OCRmyPDF for reliable PDF/A creation.")
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-pdfa", extension: "pdf")
        try ProcessRunner.run(ocrmypdf, [
            "--skip-text",
            "--output-type", "pdfa",
            "--optimize", "2",
            input.path,
            output.path
        ])
        return output
    }

    static func stamp(input: URL, options: StampOptions, outputDirectory: URL) throws -> URL {
        let source = try PDFOperations.openDocument(input)
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-stamped", extension: "pdf")
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ProfessionalPDFError.cannotCreateOutput(output)
        }

        for pageIndex in 0..<source.pageCount {
            guard let page = source.page(at: pageIndex) else { continue }
            let box = page.bounds(for: .mediaBox)
            context.beginPDFPage([kCGPDFContextMediaBox as String: box] as CFDictionary)
            page.draw(with: .mediaBox, to: context)
            drawStampOverlay(in: context, pageRect: box, pageIndex: pageIndex, pageCount: source.pageCount, options: options)
            context.endPDFPage()
        }
        context.closePDF()
        return output
    }

    static func redactText(input: URL, query: String, outputDirectory: URL) throws -> URL {
        let source = try PDFOperations.openDocument(input)
        let selections = source.findString(query, withOptions: [.caseInsensitive])
        guard !selections.isEmpty else { throw ProfessionalPDFError.noSearchMatches }

        var redactions: [Int: [CGRect]] = [:]
        for selection in selections {
            for page in selection.pages {
                let pageIndex = source.index(for: page)
                guard pageIndex != NSNotFound else { continue }
                redactions[pageIndex, default: []].append(selection.bounds(for: page).insetBy(dx: -2, dy: -2))
            }
        }

        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-redacted", extension: "pdf")
        try rasterizePDF(source, output: output, overlays: redactions)
        return output
    }

    static func extractTables(input: URL, format: TableOutputFormat, outputDirectory: URL) throws -> URL {
        let python = try EngineRegistry.require("python3", installHint: "Install Python 3 with pdfplumber and XlsxWriter.")
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-tables", extension: format.rawValue)
        let script = tableExtractionScript(format: format)
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("vmshellpdf-table-\(UUID().uuidString)")
            .appendingPathExtension("py")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: scriptURL) }
        try ProcessRunner.run(python, [scriptURL.path, input.path, output.path])
        return output
    }

    static func formFieldReport(input: URL, outputDirectory: URL) throws -> URL {
        let document = try PDFOperations.openDocument(input)
        var lines = ["VmShellPDF Form Field Report", "File: \(input.lastPathComponent)", ""]
        var count = 0

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            for annotation in page.annotations where annotation.type == "Widget" || annotation.fieldName != nil {
                count += 1
                lines.append("Field \(count)")
                lines.append("Page: \(pageIndex + 1)")
                lines.append("Name: \(annotation.fieldName ?? "(unnamed)")")
                lines.append("Type: \(annotation.widgetFieldType.rawValue)")
                lines.append("Bounds: \(annotation.bounds)")
                lines.append("")
            }
        }

        if count == 0 {
            lines.append("No fillable AcroForm fields were found. Use annotation-based form fill for flat/scanned forms.")
        }

        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-form-fields", extension: "txt")
        try lines.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    static func flattenAnnotations(input: URL, outputDirectory: URL) throws -> URL {
        let source = try PDFOperations.openDocument(input)
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(input.baseName)-flattened", extension: "pdf")
        try rasterizePDF(source, output: output, overlays: [:])
        return output
    }

    static func addSignatureText(input: URL, signer: String, outputDirectory: URL) throws -> URL {
        let options = StampOptions(
            watermark: "",
            header: "",
            footer: "Signed: \(signer)",
            includePageNumbers: false,
            batesPrefix: "",
            batesStart: 1
        )
        return try stamp(input: input, options: options, outputDirectory: outputDirectory)
    }

    static func qualityReport(original: URL, converted: URL?, outputDirectory: URL) throws -> URL {
        var lines = ["VmShellPDF Conversion Quality Report", "Generated: \(Date())", ""]
        try appendQuality(for: original, label: "Original", lines: &lines)
        if let converted {
            lines.append("")
            try appendQuality(for: converted, label: "Converted", lines: &lines)
            lines.append("")
            lines.append("Page count changed: \(pageCount(original) != pageCount(converted))")
            lines.append("Size ratio: \(String(format: "%.2f", Double(fileSize(converted)) / max(1, Double(fileSize(original)))))")
        }
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(original.baseName)-quality", extension: "txt")
        try lines.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    static func compareDocuments(left: URL, right: URL, outputDirectory: URL) throws -> URL {
        let leftText = try extractedText(from: left)
        let rightText = try extractedText(from: right)
        let diff = simpleDiff(left: leftText, right: rightText)
        let output = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(left.baseName)-compare", extension: "txt")
        try diff.write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    private static func drawStampOverlay(in context: CGContext, pageRect: CGRect, pageIndex: Int, pageCount: Int, options: StampOptions) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

        if !options.watermark.isEmpty {
            context.saveGState()
            context.translateBy(x: pageRect.midX, y: pageRect.midY)
            context.rotate(by: -.pi / 5)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 58),
                .foregroundColor: NSColor.systemRed.withAlphaComponent(0.18)
            ]
            let size = (options.watermark as NSString).size(withAttributes: attrs)
            (options.watermark as NSString).draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2), withAttributes: attrs)
            context.restoreGState()
        }

        let smallAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        if !options.header.isEmpty {
            (options.header as NSString).draw(in: CGRect(x: 36, y: pageRect.maxY - 30, width: pageRect.width - 72, height: 16), withAttributes: smallAttrs)
        }
        var footerParts: [String] = []
        if !options.footer.isEmpty { footerParts.append(options.footer) }
        if options.includePageNumbers { footerParts.append("Page \(pageIndex + 1) of \(pageCount)") }
        if !options.batesPrefix.isEmpty { footerParts.append("\(options.batesPrefix)-\(String(format: "%06d", options.batesStart + pageIndex))") }
        if !footerParts.isEmpty {
            (footerParts.joined(separator: "  |  ") as NSString).draw(in: CGRect(x: 36, y: 18, width: pageRect.width - 72, height: 16), withAttributes: smallAttrs)
        }

        NSGraphicsContext.restoreGraphicsState()
    }

    private static func rasterizePDF(_ document: PDFDocument, output: URL, overlays: [Int: [CGRect]]) throws {
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ProfessionalPDFError.cannotCreateOutput(output)
        }

        let scale: CGFloat = 2.0
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let box = page.bounds(for: .mediaBox)
            context.beginPDFPage([kCGPDFContextMediaBox as String: box] as CFDictionary)
            if let image = renderedImage(page: page, scale: scale) {
                image.draw(in: box)
            } else {
                page.draw(with: .mediaBox, to: context)
            }

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            NSColor.black.setFill()
            for rect in overlays[pageIndex] ?? [] {
                NSBezierPath(rect: rect).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
        }
        context.closePDF()
    }

    private static func renderedImage(page: PDFPage, scale: CGFloat) -> NSImage? {
        let bounds = page.bounds(for: .mediaBox)
        let pixelsWide = max(1, Int(bounds.width * scale))
        let pixelsHigh = max(1, Int(bounds.height * scale))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        bitmap.size = bounds.size
        NSGraphicsContext.saveGraphicsState()
        if let graphics = NSGraphicsContext(bitmapImageRep: bitmap) {
            NSGraphicsContext.current = graphics
            NSColor.white.setFill()
            NSRect(origin: .zero, size: bounds.size).fill()
            graphics.cgContext.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: graphics.cgContext)
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }

    private static func tableExtractionScript(format: TableOutputFormat) -> String {
        """
        import csv, sys
        try:
            import pdfplumber
        except Exception as exc:
            raise SystemExit("Missing Python package pdfplumber: %s" % exc)
        input_pdf, output_path = sys.argv[1], sys.argv[2]
        rows = []
        with pdfplumber.open(input_pdf) as pdf:
            for page_number, page in enumerate(pdf.pages, start=1):
                for table_index, table in enumerate(page.extract_tables(), start=1):
                    for row_index, row in enumerate(table, start=1):
                        rows.append([page_number, table_index, row_index] + [(cell or "") for cell in row])
        if not rows:
            rows.append(["page", "table", "row", "No tables detected"])
        if "\(format.rawValue)" == "xlsx":
            try:
                import xlsxwriter
            except Exception as exc:
                raise SystemExit("Missing Python package XlsxWriter: %s" % exc)
            workbook = xlsxwriter.Workbook(output_path)
            sheet = workbook.add_worksheet("Tables")
            for r, row in enumerate(rows):
                for c, value in enumerate(row):
                    sheet.write(r, c, value)
            workbook.close()
        else:
            with open(output_path, "w", newline="", encoding="utf-8-sig") as f:
                writer = csv.writer(f)
                writer.writerows(rows)
        """
    }

    private static func appendQuality(for url: URL, label: String, lines: inout [String]) throws {
        lines.append("\(label): \(url.lastPathComponent)")
        lines.append("Path: \(url.path)")
        lines.append("Size: \(fileSize(url)) bytes")
        lines.append("Pages: \(pageCount(url))")
        lines.append("Encrypted: \(PDFDocument(url: url)?.isEncrypted ?? false)")
        let characterCount = (try? extractedText(from: url).count) ?? 0
        lines.append("Text characters: \(characterCount)")
        if let pdffonts = EngineRegistry.executable(named: "pdffonts"), url.pathExtension.lowercased() == "pdf" {
            let fonts = (try? ProcessRunner.run(pdffonts, [url.path])) ?? ""
            let fontLines = fonts.split(separator: "\n").dropFirst(2)
            lines.append("Font entries: \(fontLines.count)")
            let embedded = fontLines.filter { $0.contains("yes") }.count
            lines.append("Embedded font hints: \(embedded)")
        }
    }

    private static func pageCount(_ url: URL) -> Int {
        PDFDocument(url: url)?.pageCount ?? 0
    }

    private static func fileSize(_ url: URL) -> UInt64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64) ?? 0
    }

    private static func extractedText(from url: URL) throws -> String {
        switch url.pathExtension.lowercased() {
        case "pdf":
            if let pdftotext = EngineRegistry.executable(named: "pdftotext") {
                return try ProcessRunner.run(pdftotext, ["-layout", url.path, "-"])
            }
            guard let document = PDFDocument(url: url) else { throw ProfessionalPDFError.cannotOpen(url) }
            var text = ""
            for index in 0..<document.pageCount {
                text += document.page(at: index)?.string ?? ""
                text += "\n"
            }
            return text
        case "txt", "csv":
            return try String(contentsOf: url)
        case "rtf", "doc", "docx", "odt":
            return try ProcessRunner.run("/usr/bin/textutil", ["-convert", "txt", "-stdout", url.path])
        default:
            if let soffice = EngineRegistry.libreOfficeExecutable() {
                let temp = FileManager.default.temporaryDirectory.appendingPathComponent("vmshellpdf-text-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: temp) }
                try ProcessRunner.run(soffice, ["--headless", "--convert-to", "txt:Text", "--outdir", temp.path, url.path])
                let txt = temp.appendingPathComponent(url.deletingPathExtension().lastPathComponent).appendingPathExtension("txt")
                return try String(contentsOf: txt)
            }
            throw ProfessionalPDFError.unsupported("Text extraction is not available for \(url.pathExtension).")
        }
    }

    private static func simpleDiff(left: String, right: String) -> String {
        let leftLines = left.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let rightLines = right.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var result = ["VmShellPDF Document Compare", ""]
        let maxCount = max(leftLines.count, rightLines.count)
        for index in 0..<maxCount {
            let leftLine = index < leftLines.count ? leftLines[index] : ""
            let rightLine = index < rightLines.count ? rightLines[index] : ""
            if leftLine != rightLine {
                result.append("@@ line \(index + 1) @@")
                if !leftLine.isEmpty { result.append("- \(leftLine)") }
                if !rightLine.isEmpty { result.append("+ \(rightLine)") }
            }
        }
        if result.count == 2 {
            result.append("No text differences detected.")
        }
        return result.joined(separator: "\n")
    }
}

private extension URL {
    var baseName: String {
        deletingPathExtension().lastPathComponent
    }
}
