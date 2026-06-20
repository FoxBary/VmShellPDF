import Foundation

struct EngineCapability: Identifiable, Hashable {
    let id: String
    let name: String
    let executable: String?
    let purpose: String

    var isAvailable: Bool { executable != nil }
}

enum EngineRegistry {
    static var bundledEnginesDirectory: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Engines", isDirectory: true)
    }

    static var capabilities: [EngineCapability] {
        [
            EngineCapability(id: "libreoffice", name: "LibreOffice / UNO", executable: libreOfficeExecutable(), purpose: "Office, OpenDocument, and PDF/A conversions"),
            EngineCapability(id: "ocrmypdf", name: "OCRmyPDF", executable: executable(named: "ocrmypdf"), purpose: "Searchable scanned PDFs, deskew, cleanup, PDF/A"),
            EngineCapability(id: "tesseract", name: "Tesseract OCR", executable: executable(named: "tesseract"), purpose: "Chinese and English OCR recognition"),
            EngineCapability(id: "ghostscript", name: "Ghostscript", executable: executable(named: "gs"), purpose: "PDF compression and print/archive optimization"),
            EngineCapability(id: "qpdf", name: "qpdf", executable: executable(named: "qpdf"), purpose: "PDF structure repair, encryption, splitting, and validation"),
            EngineCapability(id: "poppler", name: "Poppler", executable: executable(named: "pdftotext"), purpose: "Text/font inspection and table extraction support"),
            EngineCapability(id: "python", name: "Python runtime", executable: executable(named: "python3"), purpose: "pdfplumber, OpenXML, and report generation helpers"),
            EngineCapability(id: "java", name: "Java runtime", executable: executable(named: "java"), purpose: "Apache Tika, tabula-java, docx4j"),
            EngineCapability(id: "imagemagick", name: "ImageMagick", executable: executable(named: "magick"), purpose: "Image cleanup and visual form/OCR preprocessing"),
            EngineCapability(id: "pandoc", name: "Pandoc", executable: executable(named: "pandoc"), purpose: "Fallback document text and markup conversions")
        ]
    }

    static var statusSummary: String {
        let available = capabilities.filter(\.isAvailable).count
        return "\(available)/\(capabilities.count) engines ready"
    }

    static func require(_ executableName: String, installHint: String) throws -> String {
        if let executable = executable(named: executableName) {
            return executable
        }
        throw ProfessionalPDFError.missingEngine("\(executableName) is required. \(installHint)")
    }

    static func executable(named name: String) -> String? {
        if name == "python3" {
            if let bundled = bundledPythonExecutable() {
                return bundled
            }
            let projectPython = "/Users/vmshell/Downloads/VmShellPDF/VmShellPDF-macOS/.venv/bin/python"
            if FileManager.default.isExecutableFile(atPath: projectPython) {
                return projectPython
            }
        }
        if let bundled = bundledExecutable(named: name) {
            return bundled
        }
        let explicitPaths = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)"
        ]
        if let found = explicitPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            return found
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["which", name]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty ? nil : path
        } catch {
            return nil
        }
    }

    static func libreOfficeExecutable() -> String? {
        if let bundled = bundledEnginesDirectory?
            .appendingPathComponent("LibreOffice/Contents/MacOS/soffice").path,
           FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }
        return [
            "/Applications/LibreOffice.app/Contents/MacOS/soffice",
            "/Applications/Collabora Office.app/Contents/MacOS/soffice",
            "/opt/homebrew/bin/soffice",
            "/usr/local/bin/soffice",
            "/usr/bin/soffice"
        ].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func pythonModule(_ moduleName: String) -> String? {
        guard let python = executable(named: "python3") else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: python)
        process.arguments = ["-c", "import \(moduleName)"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? "\(python) -m \(moduleName)" : nil
        } catch {
            return nil
        }
    }

    private static func bundledPythonExecutable() -> String? {
        guard let engines = bundledEnginesDirectory else { return nil }
        let candidates = [
            engines.appendingPathComponent("python-venv/bin/python").path,
            engines.appendingPathComponent("python-venv/bin/python3").path
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func bundledExecutable(named name: String) -> String? {
        guard let engines = bundledEnginesDirectory else { return nil }
        let candidates = [
            engines.appendingPathComponent("bin/\(name)").path,
            engines.appendingPathComponent("bin/\(name).sh").path
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

enum ProcessRunner {
    @discardableResult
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

        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error

        try process.run()
        process.waitUntilExit()

        let stdout = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let stderr = String(decoding: error.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard process.terminationStatus == 0 else {
            let message = [stdout, stderr]
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw ProfessionalPDFError.processFailed(message.isEmpty ? "\(executable) exited with \(process.terminationStatus)" : message)
        }
        return stdout
    }
}
