import Foundation

struct StorageDirectorySummary: Equatable {
    let url: URL?
    let exists: Bool
    let fileCount: Int
    let folderCount: Int
    let pdfCount: Int
    let officeCount: Int
    let totalBytes: Int64
    let ubiquitousItemCount: Int
    let currentItemCount: Int
    let notDownloadedItemCount: Int
    let uploadingItemCount: Int
    let lastModified: Date?
    let errorMessage: String?
}

enum StorageManager {
    static func outputDirectory(preference: StoragePreference) throws -> URL {
        let manager = FileManager.default
        if preference == .iCloud, let cloud = iCloudDirectory {
            try manager.createDirectory(at: cloud, withIntermediateDirectories: true)
            return cloud
        }

        let local = try localOutputDirectory()
        try manager.createDirectory(at: local, withIntermediateDirectories: true)
        return local
    }

    static func localOutputDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return base.appendingPathComponent("VmShellPDF/Output", isDirectory: true)
    }

    static var iCloudDirectory: URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("VmShellPDF", isDirectory: true)
    }

    static var isICloudAvailable: Bool {
        iCloudDirectory != nil
    }

    static func ensureICloudDirectory() throws -> URL {
        guard let cloud = iCloudDirectory else {
            throw NSError(
                domain: "VmShellPDF.Storage",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "iCloud Drive is not available on this Mac."]
            )
        }
        try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
        return cloud
    }

    static func directorySummary(at directory: URL?) -> StorageDirectorySummary {
        guard let directory else {
            return StorageDirectorySummary(
                url: nil,
                exists: false,
                fileCount: 0,
                folderCount: 0,
                pdfCount: 0,
                officeCount: 0,
                totalBytes: 0,
                ubiquitousItemCount: 0,
                currentItemCount: 0,
                notDownloadedItemCount: 0,
                uploadingItemCount: 0,
                lastModified: nil,
                errorMessage: "Directory is unavailable."
            )
        }

        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return StorageDirectorySummary(
                url: directory,
                exists: false,
                fileCount: 0,
                folderCount: 0,
                pdfCount: 0,
                officeCount: 0,
                totalBytes: 0,
                ubiquitousItemCount: 0,
                currentItemCount: 0,
                notDownloadedItemCount: 0,
                uploadingItemCount: 0,
                lastModified: nil,
                errorMessage: nil
            )
        }

        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .fileSizeKey,
            .fileAllocatedSizeKey,
            .totalFileAllocatedSizeKey,
            .contentModificationDateKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsUploadingKey
        ]

        guard let enumerator = manager.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return StorageDirectorySummary(
                url: directory,
                exists: true,
                fileCount: 0,
                folderCount: 0,
                pdfCount: 0,
                officeCount: 0,
                totalBytes: 0,
                ubiquitousItemCount: 0,
                currentItemCount: 0,
                notDownloadedItemCount: 0,
                uploadingItemCount: 0,
                lastModified: nil,
                errorMessage: nil
            )
        }

        var fileCount = 0
        var folderCount = 0
        var pdfCount = 0
        var officeCount = 0
        var totalBytes: Int64 = 0
        var ubiquitousItemCount = 0
        var currentItemCount = 0
        var notDownloadedItemCount = 0
        var uploadingItemCount = 0
        var lastModified: Date?

        for case let itemURL as URL in enumerator {
            let values = try? itemURL.resourceValues(forKeys: keys)
            if values?.isDirectory == true {
                folderCount += 1
            } else {
                fileCount += 1
                let allocated = values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? values?.fileSize ?? 0
                totalBytes += Int64(allocated)

                let ext = itemURL.pathExtension.lowercased()
                if ext == "pdf" {
                    pdfCount += 1
                }
                if officeExtensions.contains(ext) {
                    officeCount += 1
                }
            }

            if let modified = values?.contentModificationDate,
               lastModified == nil || modified > (lastModified ?? .distantPast) {
                lastModified = modified
            }

            if values?.isUbiquitousItem == true {
                ubiquitousItemCount += 1
                if values?.ubiquitousItemDownloadingStatus == .current {
                    currentItemCount += 1
                } else if values?.ubiquitousItemDownloadingStatus == .notDownloaded {
                    notDownloadedItemCount += 1
                }
                if values?.ubiquitousItemIsUploading == true {
                    uploadingItemCount += 1
                }
            }
        }

        return StorageDirectorySummary(
            url: directory,
            exists: true,
            fileCount: fileCount,
            folderCount: folderCount,
            pdfCount: pdfCount,
            officeCount: officeCount,
            totalBytes: totalBytes,
            ubiquitousItemCount: ubiquitousItemCount,
            currentItemCount: currentItemCount,
            notDownloadedItemCount: notDownloadedItemCount,
            uploadingItemCount: uploadingItemCount,
            lastModified: lastModified,
            errorMessage: nil
        )
    }

    static func copyLocalOutputsToICloud() throws -> Int {
        let source = try localOutputDirectory()
        let destination = try ensureICloudDirectory()
        return try copyContents(from: source, to: destination)
    }

    static func startDownloadingICloudData() throws -> Int {
        let directory = try ensureICloudDirectory()
        return try applyToManagedFiles(in: directory) { url in
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
    }

    static func evictICloudDataFromLocalDisk() throws -> Int {
        let directory = try ensureICloudDirectory()
        return try applyToManagedFiles(in: directory) { url in
            try FileManager.default.evictUbiquitousItem(at: url)
        }
    }

    static func clearICloudData() throws -> Int {
        let directory = try ensureICloudDirectory()
        let contents = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for url in contents {
            try FileManager.default.removeItem(at: url)
        }
        return contents.count
    }

    static func uniqueOutputURL(directory: URL, baseName: String, extension fileExtension: String) -> URL {
        let cleanBase = baseName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleanBase.isEmpty ? "VmShellPDF" : cleanBase
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let timestamp = formatter.string(from: Date())
        return directory.appendingPathComponent("\(base)-\(timestamp).\(fileExtension)")
    }

    private static let officeExtensions: Set<String> = [
        "doc", "docx", "xls", "xlsx", "ppt", "pptx",
        "odt", "ods", "odp", "rtf", "txt", "csv"
    ]

    private static func copyContents(from source: URL, to destination: URL) throws -> Int {
        let manager = FileManager.default
        guard manager.fileExists(atPath: source.path) else { return 0 }
        let contents = try manager.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var copied = 0
        for item in contents {
            let target = uniqueDestination(for: item, in: destination)
            try manager.copyItem(at: item, to: target)
            copied += 1
        }
        return copied
    }

    private static func uniqueDestination(for source: URL, in directory: URL) -> URL {
        let manager = FileManager.default
        var candidate = directory.appendingPathComponent(source.lastPathComponent)
        guard manager.fileExists(atPath: candidate.path) else { return candidate }

        let name = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension
        var index = 2
        while manager.fileExists(atPath: candidate.path) {
            let fileName = ext.isEmpty ? "\(name)-\(index)" : "\(name)-\(index).\(ext)"
            candidate = directory.appendingPathComponent(fileName)
            index += 1
        }
        return candidate
    }

    private static func applyToManagedFiles(in directory: URL, action: (URL) throws -> Void) throws -> Int {
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard let enumerator = manager.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var applied = 0
        var firstError: Error?
        for case let itemURL as URL in enumerator {
            let values = try? itemURL.resourceValues(forKeys: Set(keys))
            guard values?.isDirectory != true else { continue }
            do {
                try action(itemURL)
                applied += 1
            } catch {
                if firstError == nil {
                    firstError = error
                }
            }
        }

        if applied == 0, let firstError {
            throw firstError
        }
        return applied
    }
}
