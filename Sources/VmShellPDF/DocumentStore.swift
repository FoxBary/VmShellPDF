import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers

@MainActor
final class DocumentStore: ObservableObject {
    @Published private(set) var files: [PDFFile] = []
    @Published var selection = Set<PDFFile.ID>()
    @Published var message: OperationMessage = .idle
    @Published var lastOutputURL: URL?

    init() {
        NotificationCenter.default.addObserver(
            forName: .vmShellPDFPendingServiceFilesChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.importPendingServiceFiles()
            }
        }
        importPendingServiceFiles()
    }

    func importFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf, .png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            Task { @MainActor in
                self?.add(urls: panel.urls)
            }
        }
    }

    func importImages() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.urls : []
    }

    func add(urls: [URL]) {
        for url in urls {
            if url.pathExtension.lowercased() == "pdf" {
                addPDF(url)
            }
        }
    }

    func clear() {
        files.removeAll()
        selection.removeAll()
        message = .idle
        lastOutputURL = nil
    }

    func selectedFiles() -> [PDFFile] {
        let selected = files.filter { selection.contains($0.id) }
        return selected.isEmpty ? files : selected
    }

    func singleSelectedFile() throws -> PDFFile {
        let selected = selectedFiles()
        guard let first = selected.first else { throw PDFOperationError.noPDF }
        return first
    }

    func outputDirectory(preference: StoragePreference) throws -> URL {
        try StorageManager.outputDirectory(preference: preference)
    }

    func complete(url: URL, label: String) {
        lastOutputURL = url
        message = .success("\(label): \(url.lastPathComponent)")
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func complete(urls: [URL], label: String) {
        lastOutputURL = urls.first
        message = .success("\(label): \(urls.count)")
        if let first = urls.first {
            NSWorkspace.shared.activateFileViewerSelecting([first])
        }
    }

    func fail(_ error: Error) {
        message = .failure(error.localizedDescription)
    }

    func openLastOutput() {
        guard let lastOutputURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([lastOutputURL])
    }

    private func addPDF(_ url: URL) {
        guard !files.contains(where: { $0.url == url }) else { return }
        let document = PDFDocument(url: url)
        let item = PDFFile(
            url: url,
            pageCount: document?.pageCount ?? 0,
            isEncrypted: document?.isEncrypted ?? false
        )
        files.append(item)
    }

    private func importPendingServiceFiles() {
        let paths = UserDefaults.standard.stringArray(forKey: DocumentServiceKeys.pendingServiceFilePaths) ?? []
        guard !paths.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: DocumentServiceKeys.pendingServiceFilePaths)
        add(urls: paths.map(URL.init(fileURLWithPath:)))
        message = .success("Imported \(paths.count) Finder item(s)")
    }
}

extension Notification.Name {
    static let vmShellPDFPendingServiceFilesChanged = Notification.Name("VmShellPDF.pendingServiceFilesChanged")
}

enum DocumentServiceKeys {
    static let pendingServiceFilePaths = "VmShellPDF.pendingServiceFilePaths"
}
