import PDFKit
import UIKit
import XCTest
import ZIPFoundation
@testable import VmShellPDF

final class IOSNativeConversionSmokeTests: XCTestCase {
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VmShellPDF-iOSTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let workDir {
            try? FileManager.default.removeItem(at: workDir)
        }
    }

    func testTextToOfficeAndOpenDocumentFormatsAreRealFiles() async throws {
        let input = try write("sample.txt", """
        VmShellPDF native iOS conversion
        Name,Amount,Status
        Alpha,128,Ready
        Beta,256,Done
        """)

        for target in [IOSDocumentFormat.docx, .xlsx, .pptx, .odt, .ods, .odp, .doc, .xls, .ppt, .pdf, .rtf, .csv] {
            let output = try await convert(input, target: target)
            try assertReadable(output, target: target)
        }
    }

    func testCSVRTFAndPDFInputsConvertLocally() async throws {
        let csv = try write("table.csv", "Name,Amount\nAlpha,128\nBeta,256\n")
        try assertZipContains(try await convert(csv, target: .xlsx), entry: "xl/worksheets/sheet1.xml", text: "Alpha")
        try assertZipContains(try await convert(csv, target: .ods), entry: "content.xml", text: "Alpha")
        let csvPDF = try await convert(csv, target: .pdf)
        XCTAssertTrue(FileManager.default.fileExists(atPath: csvPDF.path))

        let rtf = try writeRTF("rich.rtf", "VmShellPDF rich text source")
        let rtfPDF = try await convert(rtf, target: .pdf)
        XCTAssertTrue(FileManager.default.fileExists(atPath: rtfPDF.path))
        try assertZipContains(try await convert(rtf, target: .docx), entry: "word/document.xml", text: "rich text")

        let pdf = try writePDF("source.pdf", "VmShellPDF PDF source\nAlpha 128\nBeta 256")
        let text = try await convert(pdf, target: .txt)
        let extracted = try String(contentsOf: text, encoding: .utf8)
        XCTAssertTrue(extracted.localizedCaseInsensitiveContains("VmShellPDF"))
        try assertZipContains(try await convert(pdf, target: .docx), entry: "word/document.xml", text: "PDF source")
    }

    func testPDFToolsProduceOutputsWithoutRemoteEngine() async throws {
        let first = try writePDF("first.pdf", "Alpha page")
        let second = try writePDF("second.pdf", "Beta page")

        let merge = try await IOSNativeEngine.run(.merge, files: [IOSFileItem(url: first), IOSFileItem(url: second)], compareFile: nil, settings: settings(.pdf))
        XCTAssertEqual(merge.outputs.count, 1)
        XCTAssertEqual(PDFDocument(url: merge.outputs[0])?.pageCount, 2)

        let compressed = try await IOSNativeEngine.run(.compress, files: [IOSFileItem(url: first)], compareFile: nil, settings: settings(.pdf))
        XCTAssertEqual(compressed.outputs.count, 1)
        XCTAssertNotNil(PDFDocument(url: compressed.outputs[0]))

        let pdfa = try await IOSNativeEngine.run(.pdfa, files: [IOSFileItem(url: first)], compareFile: nil, settings: settings(.pdf))
        XCTAssertEqual(pdfa.outputs.count, 1)
        XCTAssertNotNil(PDFDocument(url: pdfa.outputs[0]))
        XCTAssertTrue(pdfa.report.localizedCaseInsensitiveContains("local"))
    }

    private func convert(_ input: URL, target: IOSDocumentFormat) async throws -> URL {
        let result = try await IOSNativeEngine.run(
            .convert,
            files: [IOSFileItem(url: input)],
            compareFile: nil,
            settings: settings(target)
        )
        XCTAssertEqual(result.outputs.count, 1, "Expected exactly one output for \(input.lastPathComponent) -> \(target.shortName)")
        return result.outputs[0]
    }

    private func settings(_ target: IOSDocumentFormat) -> IOSRunSettings {
        IOSRunSettings(
            targetFormat: target,
            compressionPreset: .print,
            watermarkText: "VmShellPDF",
            redactionTerms: ["Secret"],
            batesPrefix: "VMS",
            useICloudOutput: false,
            officePassword: nil
        )
    }

    private func write(_ name: String, _ text: String) throws -> URL {
        let url = workDir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func writeRTF(_ name: String, _ text: String) throws -> URL {
        let url = workDir.appendingPathComponent(name)
        let attributed = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 14)])
        let data = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        try data.write(to: url)
        return url
    }

    private func writePDF(_ name: String, _ text: String) throws -> URL {
        let url = workDir.appendingPathComponent(name)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        try renderer.writePDF(to: url) { context in
            context.beginPage()
            NSString(string: text).draw(in: CGRect(x: 72, y: 72, width: 468, height: 500), withAttributes: [
                .font: UIFont.systemFont(ofSize: 18),
                .foregroundColor: UIColor.black
            ])
        }
        return url
    }

    private func assertReadable(_ output: URL, target: IOSDocumentFormat) throws {
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path), "Missing \(output.path)")
        let size = try FileManager.default.attributesOfItem(atPath: output.path)[.size] as? NSNumber
        XCTAssertGreaterThan(size?.intValue ?? 0, 0, "Empty \(output.lastPathComponent)")

        switch target {
        case .docx:
            try assertZipContains(output, entry: "word/document.xml", text: "native iOS")
        case .xlsx:
            try assertZipContains(output, entry: "xl/worksheets/sheet1.xml", text: "Alpha")
        case .pptx:
            try assertZipContains(output, entry: "ppt/slides/slide1.xml", text: "native iOS")
        case .odt, .ods, .odp:
            try assertZipContains(output, entry: "content.xml", text: target == .ods ? "Alpha" : "native iOS")
        case .pdf:
            XCTAssertNotNil(PDFDocument(url: output))
        case .txt, .csv, .rtf, .doc, .xls, .ppt:
            let data = try Data(contentsOf: output)
            XCTAssertFalse(data.isEmpty)
        }
    }

    private func assertZipContains(_ output: URL, entry path: String, text: String) throws {
        let archive = try XCTUnwrap(Archive(url: output, accessMode: .read), "Invalid ZIP container: \(output.path)")
        let entry = try XCTUnwrap(archive[path], "Missing \(path) in \(output.lastPathComponent)")
        var data = Data()
        _ = try archive.extract(entry) { chunk in
            data.append(chunk)
        }
        let xml = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(xml.localizedCaseInsensitiveContains(text), "\(path) did not contain \(text)")
    }
}
