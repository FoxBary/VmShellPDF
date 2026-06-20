import AppKit
import SwiftUI

@main
struct VmShellPDFApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settings = AppSettings()
    @StateObject private var store = DocumentStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(store)
                .preferredColorScheme(settings.preferredColorScheme)
                .tint(settings.palette.accent)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowStyle(.titleBar)

        Settings {
            SettingsView()
                .environmentObject(settings)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.servicesProvider = self
        NSApp.activate(ignoringOtherApps: true)
    }

    @MainActor
    @objc func convertSelection(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        guard !urls.isEmpty else {
            error.pointee = "No files were provided to VmShellPDF." as NSString
            return
        }
        UserDefaults.standard.set(urls.map(\.path), forKey: DocumentServiceKeys.pendingServiceFilePaths)
        NotificationCenter.default.post(name: .vmShellPDFPendingServiceFilesChanged, object: nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
