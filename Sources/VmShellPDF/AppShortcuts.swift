import AppIntents
import Foundation

@available(macOS 13.0, iOS 16.0, *)
struct OpenVmShellPDFIntent: AppIntent {
    static let title: LocalizedStringResource = "Open VmShellPDF"
    static let description = IntentDescription("Open VmShellPDF for local PDF and office document conversion.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

@available(macOS 13.0, iOS 16.0, *)
struct OpenBatchConversionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Batch Conversion"
    static let description = IntentDescription("Open VmShellPDF to the batch conversion workflow.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

@available(macOS 13.0, iOS 16.0, *)
struct VmShellPDFShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenVmShellPDFIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Open PDF tools in \(.applicationName)"
            ],
            shortTitle: "Open VmShellPDF",
            systemImageName: "doc.richtext"
        )

        AppShortcut(
            intent: OpenBatchConversionIntent(),
            phrases: [
                "Start batch conversion in \(.applicationName)",
                "Batch convert documents in \(.applicationName)"
            ],
            shortTitle: "Batch Convert",
            systemImageName: "folder.badge.gearshape"
        )
    }
}
