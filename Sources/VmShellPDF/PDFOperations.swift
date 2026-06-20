import AppKit
import Foundation
import PDFKit

enum PDFOperationError: LocalizedError {
    case noPDF
    case needTwoPDFs
    case needOnePDF
    case needPassword
    case cannotOpen(URL)
    case cannotWrite(URL)
    case invalidPageRange
    case noImages

    var errorDescription: String? {
        switch self {
        case .noPDF:
            return "No PDF was imported."
        case .needTwoPDFs:
            return "At least two PDFs are required."
        case .needOnePDF:
            return "Exactly one PDF is required."
        case .needPassword:
            return "A password is required."
        case .cannotOpen(let url):
            return "Cannot open \(url.lastPathComponent)."
        case .cannotWrite(let url):
            return "Cannot write \(url.lastPathComponent)."
        case .invalidPageRange:
            return "Invalid page range."
        case .noImages:
            return "No image was selected."
        }
    }
}

enum PDFOperations {
    static func merge(_ files: [PDFFile], outputDirectory: URL) throws -> URL {
        guard files.count >= 2 else { throw PDFOperationError.needTwoPDFs }
        let output = PDFDocument()
        var targetIndex = 0

        for file in files {
            let source = try openDocument(file.url)
            for pageIndex in 0..<source.pageCount {
                if let page = source.page(at: pageIndex)?.copy() as? PDFPage {
                    output.insert(page, at: targetIndex)
                    targetIndex += 1
                }
            }
        }

        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "Merged", extension: "pdf")
        guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func split(_ file: PDFFile, outputDirectory: URL) throws -> [URL] {
        let source = try openDocument(file.url)
        guard source.pageCount > 0 else { throw PDFOperationError.noPDF }
        var urls: [URL] = []

        for pageIndex in 0..<source.pageCount {
            let output = PDFDocument()
            if let page = source.page(at: pageIndex)?.copy() as? PDFPage {
                output.insert(page, at: 0)
            }
            let url = outputDirectory.appendingPathComponent("\(file.name)-page-\(pageIndex + 1).pdf")
            guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
            urls.append(url)
        }

        return urls
    }

    static func rotate(_ file: PDFFile, degrees: Int, outputDirectory: URL) throws -> URL {
        let source = try openDocument(file.url)
        let output = PDFDocument()
        var targetIndex = 0

        for pageIndex in 0..<source.pageCount {
            if let page = source.page(at: pageIndex)?.copy() as? PDFPage {
                page.rotation = normalizedRotation(page.rotation + degrees)
                output.insert(page, at: targetIndex)
                targetIndex += 1
            }
        }

        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(file.name)-rotated", extension: "pdf")
        guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func extract(_ file: PDFFile, rangeText: String, outputDirectory: URL) throws -> URL {
        let source = try openDocument(file.url)
        let indexes = try pageIndexes(from: rangeText, pageCount: source.pageCount)
        let output = PDFDocument()

        for (targetIndex, sourceIndex) in indexes.enumerated() {
            if let page = source.page(at: sourceIndex)?.copy() as? PDFPage {
                output.insert(page, at: targetIndex)
            }
        }

        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(file.name)-extract", extension: "pdf")
        guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func imagesToPDF(_ imageURLs: [URL], outputDirectory: URL) throws -> URL {
        guard !imageURLs.isEmpty else { throw PDFOperationError.noImages }
        let output = PDFDocument()
        var targetIndex = 0

        for url in imageURLs {
            guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else {
                throw PDFOperationError.cannotOpen(url)
            }
            output.insert(page, at: targetIndex)
            targetIndex += 1
        }

        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "Images", extension: "pdf")
        guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func exportPNG(_ file: PDFFile, outputDirectory: URL, scale: CGFloat = 2) throws -> [URL] {
        let source = try openDocument(file.url)
        guard source.pageCount > 0 else { throw PDFOperationError.noPDF }
        var urls: [URL] = []

        for pageIndex in 0..<source.pageCount {
            guard let page = source.page(at: pageIndex) else { continue }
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
            ) else {
                continue
            }

            bitmap.size = bounds.size
            NSGraphicsContext.saveGraphicsState()
            if let context = NSGraphicsContext(bitmapImageRep: bitmap) {
                NSGraphicsContext.current = context
                NSColor.white.setFill()
                NSRect(origin: .zero, size: bounds.size).fill()
                context.cgContext.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: context.cgContext)
            }
            NSGraphicsContext.restoreGraphicsState()

            guard let data = bitmap.representation(using: .png, properties: [:]) else {
                continue
            }

            let url = outputDirectory.appendingPathComponent("\(file.name)-page-\(pageIndex + 1).png")
            try data.write(to: url)
            urls.append(url)
        }

        return urls
    }

    static func protect(_ file: PDFFile, password: String, ownerPassword: String, outputDirectory: URL) throws -> URL {
        guard !password.isEmpty else { throw PDFOperationError.needPassword }
        let source = try openDocument(file.url)
        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(file.name)-protected", extension: "pdf")
        let options: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: password,
            .ownerPasswordOption: ownerPassword.isEmpty ? password : ownerPassword
        ]
        guard source.write(to: url, withOptions: options) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func unlock(_ file: PDFFile, password: String, outputDirectory: URL) throws -> URL {
        guard !password.isEmpty else { throw PDFOperationError.needPassword }
        let source = try openDocument(file.url)
        if source.isEncrypted, source.isLocked {
            guard source.unlock(withPassword: password) else { throw PDFOperationError.cannotOpen(file.url) }
        }
        let output = PDFDocument()
        for pageIndex in 0..<source.pageCount {
            if let page = source.page(at: pageIndex)?.copy() as? PDFPage {
                output.insert(page, at: output.pageCount)
            }
        }
        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(file.name)-unlocked", extension: "pdf")
        guard output.write(to: url) else { throw PDFOperationError.cannotWrite(url) }
        return url
    }

    static func metadataReport(_ file: PDFFile, outputDirectory: URL) throws -> URL {
        let source = try openDocument(file.url)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
        var lines: [String] = [
            "VmShellPDF Metadata Report",
            "File: \(file.fileName)",
            "Path: \(file.url.path)",
            "Pages: \(source.pageCount)",
            "Encrypted: \(source.isEncrypted)",
            "Locked: \(source.isLocked)",
            "File Size: \(attributes[.size] ?? 0) bytes"
        ]

        if let attrs = source.documentAttributes {
            for key in attrs.keys.sorted(by: { "\($0)" < "\($1)" }) {
                if let value = attrs[key] {
                    lines.append("\(key): \(value)")
                }
            }
        }

        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "\(file.name)-metadata", extension: "txt")
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func openDocument(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else {
            throw PDFOperationError.cannotOpen(url)
        }
        return document
    }

    private static func normalizedRotation(_ rotation: Int) -> Int {
        let value = rotation % 360
        return value < 0 ? value + 360 : value
    }

    private static func pageIndexes(from text: String, pageCount: Int) throws -> [Int] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PDFOperationError.invalidPageRange }
        var result = OrderedSet<Int>()

        for part in trimmed.split(separator: ",") {
            let token = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if token.contains("-") {
                let pieces = token.split(separator: "-").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                guard pieces.count == 2, let start = Int(pieces[0]), let end = Int(pieces[1]), start <= end else {
                    throw PDFOperationError.invalidPageRange
                }
                for page in start...end {
                    guard page >= 1, page <= pageCount else { throw PDFOperationError.invalidPageRange }
                    result.append(page - 1)
                }
            } else {
                guard let page = Int(token), page >= 1, page <= pageCount else {
                    throw PDFOperationError.invalidPageRange
                }
                result.append(page - 1)
            }
        }

        guard !result.values.isEmpty else { throw PDFOperationError.invalidPageRange }
        return result.values
    }
}

private struct OrderedSet<Element: Hashable> {
    private var set = Set<Element>()
    private(set) var values: [Element] = []

    mutating func append(_ element: Element) {
        if set.insert(element).inserted {
            values.append(element)
        }
    }
}
