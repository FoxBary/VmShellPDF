import Foundation

struct BatchConversionResult: Identifiable {
    let id = UUID()
    let input: URL
    let output: URL?
    let attempts: Int
    let error: String?

    var succeeded: Bool { output != nil && error == nil }
}

struct BatchConversionReport {
    let results: [BatchConversionResult]
    let reportURL: URL

    var succeededCount: Int { results.filter(\.succeeded).count }
    var failedCount: Int { results.count - succeededCount }
}

enum BatchConversionService {
    static func discoverFiles(in folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        return enumerator.compactMap { item -> URL? in
            guard let url = item as? URL else { return nil }
            guard ConversionFormat.from(url: url) != nil else { return nil }
            return url
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func convert(
        inputs: [URL],
        target: ConversionFormat,
        outputDirectory: URL,
        retryFailed: Bool
    ) throws -> BatchConversionReport {
        var results: [BatchConversionResult] = []

        for input in inputs {
            var attempts = 0
            var output: URL?
            var lastError: String?
            let maxAttempts = retryFailed ? 2 : 1

            while attempts < maxAttempts && output == nil {
                attempts += 1
                do {
                    output = try UniversalConversionService.convert(input: input, target: target, outputDirectory: outputDirectory)
                    lastError = nil
                } catch {
                    lastError = error.localizedDescription
                }
            }

            results.append(BatchConversionResult(input: input, output: output, attempts: attempts, error: lastError))
        }

        let reportURL = try writeReport(results: results, outputDirectory: outputDirectory, target: target)
        return BatchConversionReport(results: results, reportURL: reportURL)
    }

    private static func writeReport(results: [BatchConversionResult], outputDirectory: URL, target: ConversionFormat) throws -> URL {
        let url = StorageManager.uniqueOutputURL(directory: outputDirectory, baseName: "Batch-\(target.fileExtension)-report", extension: "csv")
        var lines = ["input,output,status,attempts,error"]
        for result in results {
            lines.append([
                csv(result.input.path),
                csv(result.output?.path ?? ""),
                result.succeeded ? "success" : "failed",
                "\(result.attempts)",
                csv(result.error ?? "")
            ].joined(separator: ","))
        }
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func csv(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}
