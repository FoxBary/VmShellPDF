import Foundation
import CoreImage
import CoreText
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Vision
import VisionKit

@main
struct VmShellPDFiOSApp: App {
    @StateObject private var workspace = IOSWorkspace()

    var body: some Scene {
        WindowGroup {
            IOSRootView()
                .environmentObject(workspace)
        }
    }
}

@MainActor
final class IOSWorkspace: ObservableObject {
    @Published var files: [IOSFileItem] = []
    @Published var compareFile: IOSFileItem?
    @Published var targetFormat: IOSDocumentFormat = .pdf
    @Published var compressionPreset: IOSCompressionPreset = .print
    @Published var watermarkText = "VmShellPDF"
    @Published var redactionTerms = ""
    @Published var batesPrefix = "VMS"
    @Published var status = ""
    @Published var isRunning = false
    @Published var outputs: [URL] = []
    @Published var report: String = ""

    @AppStorage("ios.useICloudOutput") var useICloudOutput = true
    @AppStorage("ios.languagePreference") var languagePreference: IOSAppLanguage = .system
    @AppStorage("ios.themePreference") var themePreference: IOSAppTheme = .system
    @AppStorage("ios.officePassword") var officePassword = ""

    let readableTypes: [UTType] = IOSDocumentFormat.allCases.map(\.utType)

    var language: IOSLanguage {
        switch languagePreference {
        case .system:
            return Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true ? .chinese : .english
        case .english:
            return .english
        case .simplifiedChinese, .traditionalChinese:
            return .chinese
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch themePreference {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    func importFiles(_ urls: [URL]) {
        var added: [IOSFileItem] = []
        for url in urls {
            do {
                let copy = try IOSFileAccess.copyIntoWorkspace(url)
                added.append(IOSFileItem(url: copy))
            } catch {
                status = error.localizedDescription
            }
        }
        files.append(contentsOf: added)
        if !added.isEmpty {
            status = IOSCopy.selected(added.count, language)
        }
    }

    func importCompareFile(_ url: URL) {
        do {
            compareFile = IOSFileItem(url: try IOSFileAccess.copyIntoWorkspace(url))
            status = IOSCopy.compareReady(language)
        } catch {
            status = error.localizedDescription
        }
    }

    func remove(_ item: IOSFileItem) {
        files.removeAll { $0.id == item.id }
    }

    func clear() {
        files.removeAll()
        compareFile = nil
        outputs.removeAll()
        report = ""
        status = IOSCopy.ready(language)
    }

    func run(_ action: IOSAction) {
        guard !files.isEmpty else {
            status = IOSCopy.chooseFiles(language)
            return
        }

        isRunning = true
        status = IOSCopy.running(action, language)
        outputs.removeAll()
        report = ""

        let settings = IOSRunSettings(
            targetFormat: targetFormat,
            compressionPreset: compressionPreset,
            watermarkText: watermarkText,
            redactionTerms: redactionTerms.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty },
            batesPrefix: batesPrefix,
            useICloudOutput: useICloudOutput,
            officePassword: officePassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : officePassword
        )
        let inputFiles = files
        let compare = compareFile

        Task {
            do {
                let result = try await IOSNativeEngine.run(action, files: inputFiles, compareFile: compare, settings: settings)
                await MainActor.run {
                    outputs = result.outputs
                    report = result.report
                    status = IOSCopy.finished(result.outputs.count, language)
                    isRunning = false
                }
            } catch {
                await MainActor.run {
                    status = error.localizedDescription
                    isRunning = false
                }
            }
        }
    }
}

struct IOSRootView: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @State private var selectedTab: IOSAppTab = .workspace

    var body: some View {
        TabView(selection: $selectedTab) {
            IOSWorkbenchView(selectedTab: $selectedTab)
                .tabItem {
                    Label(IOSCopy.workspace(workspace.language), systemImage: "doc.text.magnifyingglass")
                }
                .tag(IOSAppTab.workspace)

            IOSScanView()
                .tabItem {
                    Label(IOSCopy.scan(workspace.language), systemImage: "camera.viewfinder")
                }
                .tag(IOSAppTab.scan)

            IOSSettingsView()
                .tabItem {
                    Label(IOSCopy.settings(workspace.language), systemImage: "slider.horizontal.3")
                }
                .tag(IOSAppTab.settings)

            IOSAboutView()
                .tabItem {
                    Label(IOSCopy.about(workspace.language), systemImage: "building.2")
                }
                .tag(IOSAppTab.about)
        }
        .tint(IOSTheme.accent)
        .preferredColorScheme(workspace.preferredColorScheme)
    }
}

private struct IOSWorkbenchView: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @Binding var selectedTab: IOSAppTab
    @State private var importerMode: IOSImporterMode?

    var body: some View {
        ZStack(alignment: .top) {
            IOSTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    IOSStatusDeck()
                    IOSImportPanel(importerMode: $importerMode)
                    IOSFormatStrip()
                    IOSActionGrid(importerMode: $importerMode)
                    IOSOutputPanel()
                    IOSLocalEnginePanel()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 116)
            }
        }
        .fileImporter(
            isPresented: Binding(
                get: { importerMode != nil },
                set: { if !$0 { importerMode = nil } }
            ),
            allowedContentTypes: workspace.readableTypes,
            allowsMultipleSelection: importerMode == .primary
        ) { result in
            defer { importerMode = nil }
            switch result {
            case .success(let urls):
                guard let mode = importerMode else { return }
                if mode == .compare, let first = urls.first {
                    workspace.importCompareFile(first)
                } else {
                    workspace.importFiles(urls)
                }
            case .failure(let error):
                workspace.status = error.localizedDescription
            }
        }
    }
}

private struct IOSAppLogo: View {
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "AppLogo", withExtension: "png"),
               let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
            } else {
                Image(systemName: "doc.richtext.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(IOSTheme.accent)
                    .padding(size * 0.18)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

private struct IOSStatusDeck: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IOSAppLogo(size: 44, radius: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("VmShellPDF")
                        .font(.headline.weight(.bold))
                    Text(IOSCopy.heroSubtitle(workspace.language))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                IOSMetric(
                    symbol: "doc.on.doc",
                    title: IOSCopy.files(workspace.language),
                    value: "\(workspace.files.count)",
                    tint: .blue
                )
                IOSMetric(
                    symbol: "square.and.arrow.down",
                    title: IOSCopy.outputs(workspace.language),
                    value: "\(workspace.outputs.count)",
                    tint: .green
                )
                IOSMetric(
                    symbol: workspace.useICloudOutput ? "icloud.fill" : "lock.doc.fill",
                    title: "iCloud",
                    value: workspace.useICloudOutput ? IOSCopy.on(workspace.language) : IOSCopy.off(workspace.language),
                    tint: workspace.useICloudOutput ? .cyan : .secondary
                )
            }

            HStack(spacing: 8) {
                IOSRuntimePill(text: "\(IOSRuntimeBundle.formatCount) \(IOSCopy.formats(workspace.language))", symbol: "doc.richtext")
                IOSRuntimePill(text: "\(IOSRuntimeBundle.nativeFeatureCount) \(IOSCopy.native(workspace.language))", symbol: "cpu")
                IOSRuntimePill(text: IOSCopy.local(workspace.language), symbol: "checkmark.shield")
            }
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(IOSTheme.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.05), radius: 18, y: 8)
    }
}

private struct IOSRuntimePill: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

private struct IOSMetric: View {
    let symbol: String
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct IOSImportPanel: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @Binding var importerMode: IOSImporterMode?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IOSPanelHeader(
                title: IOSCopy.documents(workspace.language),
                symbol: "folder.badge.plus",
                tint: .blue
            ) {
                Button {
                    importerMode = .primary
                } label: {
                    Label(IOSCopy.importFiles(workspace.language), systemImage: "tray.and.arrow.down.fill")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if workspace.files.isEmpty {
                IOSImportEmptyState {
                    importerMode = .primary
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(workspace.files) { file in
                        IOSFileRow(file: file) {
                            workspace.remove(file)
                        }
                    }
                }
            }

            Text(workspace.status.isEmpty ? IOSCopy.ready(workspace.language) : workspace.status)
                .font(.footnote)
                .foregroundStyle(workspace.isRunning ? IOSTheme.accent : .secondary)
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSPanelHeader<Trailing: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(title)
                .font(.headline)
            Spacer()
            trailing()
        }
    }
}

private struct IOSImportEmptyState: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    let importFiles: () -> Void

    var body: some View {
        Button(action: importFiles) {
            VStack(spacing: 10) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(IOSTheme.accent)
                Text(IOSCopy.emptyTitle(workspace.language))
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(IOSCopy.emptyMessage(workspace.language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 12)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 144)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [7, 6]))
                    .foregroundStyle(IOSTheme.accent.opacity(0.35))
            )
        }
        .buttonStyle(.plain)
    }
}

private struct IOSFileRow: View {
    let file: IOSFileItem
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: file.format.symbol)
                .font(.title3)
                .foregroundStyle(file.format.color)
                .frame(width: 34, height: 34)
                .background(file.format.color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(file.url.lastPathComponent)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(file.format.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct IOSFormatStrip: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IOSPanelHeader(
                title: IOSCopy.targetFormat(workspace.language),
                symbol: "arrow.right.doc.on.clipboard",
                tint: workspace.targetFormat.color
            ) {
                Picker("", selection: $workspace.targetFormat) {
                    ForEach(IOSDocumentFormat.allCases) { format in
                        Label(format.shortName.uppercased(), systemImage: format.symbol).tag(format)
                    }
                }
                .pickerStyle(.menu)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(IOSDocumentFormat.allCases) { format in
                        Button {
                            workspace.targetFormat = format
                        } label: {
                            IOSFormatBadge(format: format, selected: workspace.targetFormat == format)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSFormatBadge: View {
    let format: IOSDocumentFormat
    let selected: Bool

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(format.color.opacity(selected ? 0.18 : 0.10))
                Image(systemName: format.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(format.color)
            }
            .frame(width: 38, height: 34)

            Text(format.shortName.uppercased())
                .font(.caption2.weight(.heavy))
                .foregroundStyle(selected ? format.color : .primary)
                .lineLimit(1)
        }
        .frame(width: 64, height: 72)
        .background(selected ? format.color.opacity(0.11) : Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(selected ? format.color.opacity(0.55) : .clear, lineWidth: 1.3)
        )
    }
}

private struct IOSActionGrid: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @Binding var importerMode: IOSImporterMode?

    private let columns = [GridItem(.adaptive(minimum: 158), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IOSPanelHeader(
                title: IOSCopy.tools(workspace.language),
                symbol: "wand.and.stars",
                tint: .purple
            ) {
                if workspace.isRunning {
                    ProgressView()
                }
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(IOSAction.allCases) { action in
                    IOSActionCard(action: action) {
                        if action == .compare {
                            importerMode = .compare
                        } else {
                            workspace.run(action)
                        }
                    }
                    .disabled(workspace.isRunning)
                }
            }

            if workspace.compareFile != nil {
                Button {
                    workspace.run(.compare)
                } label: {
                    Label(IOSCopy.runCompare(workspace.language), systemImage: "arrow.triangle.branch")
                }
                .buttonStyle(.borderedProminent)
                .disabled(workspace.isRunning)
            }

            IOSOptionsPanel()
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSActionCard: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    let action: IOSAction
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: action.symbol)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(action.color)
                        .frame(width: 34, height: 34)
                        .background(action.color.opacity(0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                Text(action.title(workspace.language))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Text(action.subtitle(workspace.language))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 108)
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(action.color.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct IOSOptionsPanel: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(IOSCopy.compression(workspace.language))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker(IOSCopy.compression(workspace.language), selection: $workspace.compressionPreset) {
                    ForEach(IOSCompressionPreset.allCases) { preset in
                        Text(preset.title(workspace.language)).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
            }

            IOSOptionField(
                title: IOSCopy.watermarkPlaceholder(workspace.language),
                symbol: "character.textbox",
                text: $workspace.watermarkText
            )

            IOSOptionField(
                title: IOSCopy.redactionPlaceholder(workspace.language),
                symbol: "rectangle.fill.on.rectangle.fill",
                text: $workspace.redactionTerms
            )

            IOSOptionField(
                title: IOSCopy.batesPlaceholder(workspace.language),
                symbol: "number.square",
                text: $workspace.batesPrefix
            )
        }
    }
}

private struct IOSOptionField: View {
    let title: String
    let symbol: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IOSTheme.accent)
                .frame(width: 28)
            TextField(title, text: $text)
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }
}

private struct IOSOutputPanel: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IOSPanelHeader(
                title: IOSCopy.results(workspace.language),
                symbol: "tray.full",
                tint: .green
            ) {
                Button(IOSCopy.clear(workspace.language)) {
                    workspace.clear()
                }
                .font(.footnote)
            }

            if workspace.outputs.isEmpty && workspace.report.isEmpty {
                Text(IOSCopy.noOutputs(workspace.language))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                ForEach(workspace.outputs, id: \.self) { url in
                    HStack {
                        Image(systemName: IOSDocumentFormat.from(url).symbol)
                            .foregroundStyle(IOSDocumentFormat.from(url).color)
                        Text(url.lastPathComponent)
                            .lineLimit(1)
                        Spacer()
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                if !workspace.report.isEmpty {
                    Text(workspace.report)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSLocalEnginePanel: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "cpu")
                    .foregroundStyle(IOSTheme.accent)
                Text(IOSCopy.engineTitle(workspace.language))
                    .font(.headline)
                Spacer()
                Text("iOS")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(IOSTheme.accent)
            }
            Text(IOSCopy.engineMessage(workspace.language))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(IOSTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSScanView: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @State private var showScanner = false
    @State private var scannedPages: [UIImage] = []
    @State private var scannedPDF: URL?
    @State private var scanStatus = ""
    @State private var processing = false

    var body: some View {
        ZStack {
            IOSTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        IOSPanelHeader(
                            title: IOSCopy.documentCamera(workspace.language),
                            symbol: "doc.viewfinder",
                            tint: .indigo
                        ) {
                            EmptyView()
                        }

                        Text(IOSCopy.scanMessage(workspace.language))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            if VNDocumentCameraViewController.isSupported {
                                showScanner = true
                            } else {
                                scanStatus = IOSCopy.cameraUnavailable(workspace.language)
                            }
                        } label: {
                            Label(IOSCopy.startContinuousScan(workspace.language), systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        if processing {
                            ProgressView(IOSCopy.generatingPDF(workspace.language))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if !scanStatus.isEmpty {
                            Label(scanStatus, systemImage: "info.circle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .iosCard()

                    if !scannedPages.isEmpty || scannedPDF != nil {
                        VStack(alignment: .leading, spacing: 12) {
                            IOSPanelHeader(
                                title: IOSCopy.scanResult(workspace.language),
                                symbol: "doc.richtext",
                                tint: .green
                            ) {
                                Text("\(scannedPages.count)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                            }

                            if !scannedPages.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(Array(scannedPages.enumerated()), id: \.offset) { index, image in
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 92, height: 122)
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                                .overlay(alignment: .bottomTrailing) {
                                                    Text("\(index + 1)")
                                                        .font(.caption2.weight(.bold))
                                                        .padding(6)
                                                        .background(.regularMaterial, in: Circle())
                                                        .padding(5)
                                                }
                                        }
                                    }
                                }
                            }

                            if let scannedPDF {
                                HStack(spacing: 10) {
                                    Image(systemName: "doc.richtext.fill")
                                        .foregroundStyle(.red)
                                    Text(scannedPDF.lastPathComponent)
                                        .lineLimit(1)
                                    Spacer()
                                    ShareLink(item: scannedPDF) {
                                        Image(systemName: "square.and.arrow.up")
                                    }
                                }
                                .padding(10)
                                .background(Color(.secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .iosCard()
                    }

                    IOSLocalEnginePanel()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 116)
            }
        }
        .sheet(isPresented: $showScanner) {
            IOSDocumentCameraScanner { result in
                switch result {
                case .success(let images):
                    handleScannedImages(images)
                case .failure(let error):
                    scanStatus = error.localizedDescription
                }
            }
            .ignoresSafeArea()
        }
    }

    private func handleScannedImages(_ images: [UIImage]) {
        guard !images.isEmpty else {
            scanStatus = IOSCopy.noScanPages(workspace.language)
            return
        }

        processing = true
        scanStatus = IOSCopy.generatingPDF(workspace.language)
        Task {
            do {
                let cleaned = images.map { IOSScanPDFWriter.enhancedDocumentImage($0) }
                let output = try IOSScanPDFWriter.write(images: cleaned, useICloud: workspace.useICloudOutput)
                await MainActor.run {
                    scannedPages = cleaned
                    scannedPDF = output
                    workspace.outputs.insert(output, at: 0)
                    workspace.status = IOSCopy.finished(1, workspace.language)
                    scanStatus = IOSCopy.scanFinished(workspace.language, count: cleaned.count)
                    processing = false
                }
            } catch {
                await MainActor.run {
                    scanStatus = error.localizedDescription
                    processing = false
                }
            }
        }
    }
}

private struct IOSDocumentCameraScanner: UIViewControllerRepresentable {
    let completion: (Result<[UIImage], Error>) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(completion: completion)
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let completion: (Result<[UIImage], Error>) -> Void

        init(completion: @escaping (Result<[UIImage], Error>) -> Void) {
            self.completion = completion
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            for index in 0..<scan.pageCount {
                images.append(scan.imageOfPage(at: index))
            }
            controller.dismiss(animated: true) {
                self.completion(.success(images))
            }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            controller.dismiss(animated: true) {
                self.completion(.failure(error))
            }
        }
    }
}

private enum IOSScanPDFWriter {
    static func enhancedDocumentImage(_ image: UIImage) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        let filtered = ciImage
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.18,
                kCIInputContrastKey: 1.18,
                kCIInputBrightnessKey: 0.04
            ])
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.42
            ])
        guard let cgImage = CIContext().createCGImage(filtered, from: filtered.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    static func write(images: [UIImage], useICloud: Bool) throws -> URL {
        let output = try IOSFileAccess.outputURL(named: "Scanned-Document", extension: "pdf", useICloud: useICloud)
        let pageSize = CGSize(width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        try renderer.writePDF(to: output) { context in
            for image in images {
                context.beginPage()
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: pageSize))
                image.draw(in: fittedRect(for: image.size, pageSize: pageSize).insetBy(dx: 18, dy: 18))
            }
        }
        return output
    }

    private static func fittedRect(for imageSize: CGSize, pageSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(origin: .zero, size: pageSize)
        }
        let scale = min(pageSize.width / imageSize.width, pageSize.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (pageSize.width - size.width) / 2,
            y: (pageSize.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }
}

private struct IOSSettingsView: View {
    @EnvironmentObject private var workspace: IOSWorkspace
    @State private var iCloudSummary = IOSStorageManager.directorySummary(at: IOSStorageManager.iCloudDirectory)
    @State private var localSummary = IOSStorageManager.directorySummary(at: try? IOSFileAccess.localOutputDirectory())
    @State private var operationMessage = ""
    @State private var showingClearConfirmation = false

    var body: some View {
        ZStack {
            IOSTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        IOSPanelHeader(
                            title: IOSCopy.application(workspace.language),
                            symbol: "app.badge",
                            tint: .blue
                        ) {
                            EmptyView()
                        }

                        IOSPickerRow(title: IOSCopy.language(workspace.language), symbol: "globe") {
                            Picker(IOSCopy.language(workspace.language), selection: $workspace.languagePreference) {
                                ForEach(IOSAppLanguage.allCases) { language in
                                    Text(language.title(workspace.language)).tag(language)
                                }
                            }
                            .pickerStyle(.menu)
                        }

                        Divider()

                        IOSPickerRow(title: IOSCopy.theme(workspace.language), symbol: "paintpalette") {
                            Picker(IOSCopy.theme(workspace.language), selection: $workspace.themePreference) {
                                ForEach(IOSAppTheme.allCases) { theme in
                                    Text(theme.title(workspace.language)).tag(theme)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 220)
                        }

                        Divider()

                        Toggle(IOSCopy.iCloudOutput(workspace.language), isOn: $workspace.useICloudOutput)
                    }
                    .iosCard()

                    VStack(alignment: .leading, spacing: 14) {
                        IOSPanelHeader(
                            title: IOSCopy.iCloudManagement(workspace.language),
                            symbol: IOSStorageManager.isICloudAvailable ? "icloud.fill" : "icloud.slash",
                            tint: .cyan
                        ) {
                            Button {
                                refresh()
                                operationMessage = IOSCopy.rescanned(workspace.language)
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.plain)
                        }

                        IOSICloudHeroCard(
                            language: workspace.language,
                            useICloudOutput: workspace.useICloudOutput,
                            iCloudSummary: iCloudSummary,
                            localSummary: localSummary
                        )

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 10)], spacing: 10) {
                            IOSStorageMetric(title: IOSCopy.availability(workspace.language), value: IOSStorageManager.isICloudAvailable ? IOSCopy.readyValue(workspace.language) : IOSCopy.unavailable(workspace.language), icon: "checkmark.seal")
                            IOSStorageMetric(title: IOSCopy.cloudFiles(workspace.language), value: "\(iCloudSummary.fileCount)", icon: "doc.on.icloud")
                            IOSStorageMetric(title: IOSCopy.cloudSize(workspace.language), value: IOSFormatters.bytes(iCloudSummary.totalBytes), icon: "externaldrive.badge.icloud")
                            IOSStorageMetric(title: IOSCopy.localOutput(workspace.language), value: "\(localSummary.fileCount)", icon: "internaldrive")
                            IOSStorageMetric(title: IOSCopy.pdfFiles(workspace.language), value: "\(iCloudSummary.pdfCount)", icon: "doc.richtext")
                            IOSStorageMetric(title: IOSCopy.pendingDownloads(workspace.language), value: "\(iCloudSummary.notDownloadedItemCount)", icon: "arrow.down.circle")
                        }

                        IOSICloudStateRow(summary: iCloudSummary, language: workspace.language)
                        IOSStoragePathRow(title: IOSCopy.iCloudContainer(workspace.language), summary: iCloudSummary)
                        IOSStoragePathRow(title: IOSCopy.localOutputFolder(workspace.language), summary: localSummary)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            Button {
                                workspace.useICloudOutput = true
                                operationMessage = IOSCopy.defaultICloud(workspace.language)
                                refresh()
                            } label: {
                                Label(IOSCopy.useICloud(workspace.language), systemImage: "icloud.and.arrow.up")
                            }
                            .disabled(!IOSStorageManager.isICloudAvailable)

                            Button {
                                workspace.useICloudOutput = false
                                operationMessage = IOSCopy.defaultLocal(workspace.language)
                                refresh()
                            } label: {
                                Label(IOSCopy.useLocal(workspace.language), systemImage: "internaldrive")
                            }

                            Button {
                                runOperation(success: IOSCopy.iCloudFolderReady(workspace.language)) {
                                    _ = try IOSStorageManager.ensureICloudDirectory()
                                }
                            } label: {
                                Label(IOSCopy.createICloudFolder(workspace.language), systemImage: "folder.badge.plus")
                            }
                            .disabled(!IOSStorageManager.isICloudAvailable)

                            Button {
                                runCountOperation { count in
                                    IOSCopy.copiedLocalToICloud(workspace.language, count: count)
                                } action: {
                                    try IOSStorageManager.copyLocalOutputsToICloud()
                                }
                            } label: {
                                Label(IOSCopy.copyLocalToICloud(workspace.language), systemImage: "square.and.arrow.up.on.square")
                            }
                            .disabled(!IOSStorageManager.isICloudAvailable || localSummary.fileCount == 0)

                            Button {
                                runCountOperation { count in
                                    IOSCopy.copiedICloudToLocal(workspace.language, count: count)
                                } action: {
                                    try IOSStorageManager.copyICloudOutputsToLocal()
                                }
                            } label: {
                                Label(IOSCopy.copyICloudToLocal(workspace.language), systemImage: "square.and.arrow.down.on.square")
                            }
                            .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                            Button {
                                runCountOperation { count in
                                    IOSCopy.downloadRequested(workspace.language, count: count)
                                } action: {
                                    try IOSStorageManager.startDownloadingICloudData()
                                }
                            } label: {
                                Label(IOSCopy.downloadCloud(workspace.language), systemImage: "icloud.and.arrow.down")
                            }
                            .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                            Button {
                                runCountOperation { count in
                                    IOSCopy.cacheReleased(workspace.language, count: count)
                                } action: {
                                    try IOSStorageManager.evictICloudDataFromLocalDisk()
                                }
                            } label: {
                                Label(IOSCopy.releaseCache(workspace.language), systemImage: "externaldrive.badge.xmark")
                            }
                            .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                            Button(role: .destructive) {
                                runCountOperation { count in
                                    IOSCopy.clearedLocalOutputs(workspace.language, count: count)
                                } action: {
                                    try IOSStorageManager.clearLocalOutputs()
                                }
                            } label: {
                                Label(IOSCopy.clearLocal(workspace.language), systemImage: "internaldrive.fill.badge.minus")
                            }
                            .disabled(localSummary.fileCount == 0)
                        }
                        .buttonStyle(.bordered)

                        Button(role: .destructive) {
                            showingClearConfirmation = true
                        } label: {
                            Label(IOSCopy.clearICloud(workspace.language), systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!iCloudSummary.exists || iCloudSummary.fileCount == 0)

                        if !operationMessage.isEmpty {
                            Label(operationMessage, systemImage: "info.circle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .iosCard()

                    VStack(alignment: .leading, spacing: 12) {
                        IOSPanelHeader(
                            title: IOSCopy.runtime(workspace.language),
                            symbol: "cpu",
                            tint: .purple
                        ) {
                            EmptyView()
                        }

                        Text(IOSCopy.runtimeSummary(
                            workspace.language,
                            formats: IOSRuntimeBundle.formatCount,
                            native: IOSRuntimeBundle.nativeFeatureCount
                        ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                        IOSPolicyRow(icon: "lock.shield", text: IOSCopy.privacyLocal(workspace.language))
                        IOSPolicyRow(icon: "icloud", text: IOSCopy.privacyICloud(workspace.language))
                        IOSPolicyRow(icon: "network.slash", text: IOSCopy.privacyNoRemote(workspace.language))
                    }
                    .iosCard()

                    IOSCopyrightFooter()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 116)
            }
        }
        .onAppear(perform: refresh)
        .alert(IOSCopy.clearICloudConfirm(workspace.language), isPresented: $showingClearConfirmation) {
            Button(IOSCopy.cancel(workspace.language), role: .cancel) {}
            Button(IOSCopy.clear(workspace.language), role: .destructive) {
                runCountOperation { count in
                    IOSCopy.removedFromICloud(workspace.language, count: count)
                } action: {
                    try IOSStorageManager.clearICloudData()
                }
            }
        } message: {
            Text(IOSCopy.clearICloudMessage(workspace.language))
        }
    }

    private func refresh() {
        iCloudSummary = IOSStorageManager.directorySummary(at: IOSStorageManager.iCloudDirectory)
        localSummary = IOSStorageManager.directorySummary(at: try? IOSFileAccess.localOutputDirectory())
    }

    private func runOperation(success: String, action: () throws -> Void) {
        do {
            try action()
            operationMessage = success
        } catch {
            operationMessage = error.localizedDescription
        }
        refresh()
    }

    private func runCountOperation(message: (Int) -> String, action: () throws -> Int) {
        do {
            operationMessage = message(try action())
        } catch {
            operationMessage = error.localizedDescription
        }
        refresh()
    }
}

private struct IOSAboutView: View {
    @EnvironmentObject private var workspace: IOSWorkspace

    var body: some View {
        ZStack {
            IOSTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 13) {
                        IOSAppLogo(size: 74, radius: 16)
                            .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
                        Text("VmShell INC")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                        Text(IOSCopy.aboutSubtitle(workspace.language))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 10)], spacing: 10) {
                        ForEach(IOSAboutCopy.valueItems(workspace.language)) { item in
                            IOSAboutValueCard(item: item)
                        }
                    }

                    ForEach(IOSAboutCopy.sections(workspace.language)) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            IOSPanelHeader(title: section.title, symbol: section.icon, tint: IOSTheme.accent) {
                                EmptyView()
                            }
                            ForEach(section.paragraphs, id: \.self) { paragraph in
                                Text(paragraph)
                                    .font(.body)
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .iosCard()
                    }

                    VStack(spacing: 10) {
                        Text(IOSCopy.aboutBeliefTitle(workspace.language))
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Text("Technology Connects The World, Innovation Drives The Future.")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(IOSTheme.accent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .background(IOSTheme.accent.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 7) {
                        Label("VmShell INC", systemImage: "mappin.and.ellipse")
                            .font(.headline)
                        Text("Address: 30 North Gould St Ste R")
                        Text("Sheridan, WY 82801")
                        Text("United States")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .font(.callout)
                    .iosCard()

                    IOSCopyrightFooter()
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 116)
            }
        }
    }
}

private extension View {
    func iosCard() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(IOSTheme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(IOSTheme.border, lineWidth: 1))
    }
}

private struct IOSPageHeader: View {
    let icon: String
    let title: String
    let subtitle: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.13))
                .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.title2.weight(.bold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .iosCard()
    }
}

private struct IOSPickerRow<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(IOSTheme.accent)
                .frame(width: 28)
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
            content()
        }
    }
}

private struct IOSStorageMetric: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.headline.weight(.semibold))
                .foregroundStyle(IOSTheme.accent)
            Text(value)
                .font(.headline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.74)
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct IOSICloudHeroCard: View {
    let language: IOSLanguage
    let useICloudOutput: Bool
    let iCloudSummary: IOSStorageSummary
    let localSummary: IOSStorageSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.cyan.opacity(0.14))
                    Image(systemName: iCloudSummary.exists ? "icloud.fill" : "icloud.slash")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.cyan)
                }
                .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: 5) {
                    Text(language == .chinese ? "iCloud 文稿中心" : "iCloud Document Hub")
                        .font(.headline.weight(.bold))
                    Text(useICloudOutput
                         ? (language == .chinese ? "当前新文件默认输出到 iCloud。" : "New output files are currently routed to iCloud by default.")
                         : (language == .chinese ? "当前新文件默认保存在本地，仍可手动同步到 iCloud。" : "New output files are currently kept on device and can still be synced to iCloud manually."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                IOSRuntimePill(
                    text: language == .chinese
                        ? "iCloud \(iCloudSummary.fileCount)"
                        : "iCloud \(iCloudSummary.fileCount)",
                    symbol: "icloud"
                )
                IOSRuntimePill(
                    text: language == .chinese
                        ? "本地 \(localSummary.fileCount)"
                        : "Local \(localSummary.fileCount)",
                    symbol: "internaldrive"
                )
                IOSRuntimePill(
                    text: iCloudSummary.lastModified.map(IOSFormatters.dateTime) ?? (language == .chinese ? "无最近活动" : "No recent activity"),
                    symbol: "clock"
                )
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color.cyan.opacity(0.14), Color.blue.opacity(0.07), Color.white.opacity(0.86)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.cyan.opacity(0.18), lineWidth: 1))
    }
}

private struct IOSICloudStateRow: View {
    let summary: IOSStorageSummary
    let language: IOSLanguage

    var body: some View {
        HStack(spacing: 10) {
            IOSCloudBadge(
                text: language == .chinese ? "已下载 \(summary.currentItemCount)" : "Downloaded \(summary.currentItemCount)",
                tint: .green,
                symbol: "arrow.down.circle.fill"
            )
            IOSCloudBadge(
                text: language == .chinese ? "待下载 \(summary.notDownloadedItemCount)" : "Pending \(summary.notDownloadedItemCount)",
                tint: .orange,
                symbol: "icloud.and.arrow.down"
            )
            IOSCloudBadge(
                text: language == .chinese ? "上传中 \(summary.uploadingItemCount)" : "Uploading \(summary.uploadingItemCount)",
                tint: .blue,
                symbol: "icloud.and.arrow.up"
            )
        }
    }
}

private struct IOSCloudBadge: View {
    let text: String
    let tint: Color
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(tint.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 11))
    }
}

private struct IOSStoragePathRow: View {
    let title: String
    let summary: IOSStorageSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label(title, systemImage: summary.exists ? "folder" : "folder.badge.questionmark")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(summary.exists ? "\(summary.fileCount)" : "--")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            Text(summary.url?.path(percentEncoded: false) ?? summary.errorMessage ?? "Unavailable")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
        .padding(11)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct IOSPolicyRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(IOSTheme.accent)
                .frame(width: 24)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct IOSCopyrightFooter: View {
    var body: some View {
        VStack(spacing: 5) {
            Text("Version : V1.0")
            Link("https://vmshell.com", destination: URL(string: "https://vmshell.com")!)
            Text("Copyright © VmShell INC")
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

private struct IOSAboutValueCard: View {
    let item: IOSAboutItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: item.icon)
                .font(.headline.weight(.semibold))
                .foregroundStyle(IOSTheme.accent)
            Text(item.title)
                .font(.subheadline.weight(.bold))
            Text(item.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

private struct IOSStorageSummary: Equatable {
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

private enum IOSStorageManager {
    static var iCloudDirectory: URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents/VmShellPDF", isDirectory: true)
    }

    static var isICloudAvailable: Bool {
        iCloudDirectory != nil
    }

    static func ensureICloudDirectory() throws -> URL {
        guard let directory = iCloudDirectory else {
            throw NSError(
                domain: "VmShellPDF.iCloud",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "iCloud Drive is not available."]
            )
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func directorySummary(at directory: URL?) -> IOSStorageSummary {
        guard let directory else {
            return IOSStorageSummary(url: nil, exists: false, fileCount: 0, folderCount: 0, pdfCount: 0, officeCount: 0, totalBytes: 0, ubiquitousItemCount: 0, currentItemCount: 0, notDownloadedItemCount: 0, uploadingItemCount: 0, lastModified: nil, errorMessage: "Unavailable")
        }

        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return IOSStorageSummary(url: directory, exists: false, fileCount: 0, folderCount: 0, pdfCount: 0, officeCount: 0, totalBytes: 0, ubiquitousItemCount: 0, currentItemCount: 0, notDownloadedItemCount: 0, uploadingItemCount: 0, lastModified: nil, errorMessage: nil)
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
        guard let enumerator = manager.enumerator(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else {
            return IOSStorageSummary(url: directory, exists: true, fileCount: 0, folderCount: 0, pdfCount: 0, officeCount: 0, totalBytes: 0, ubiquitousItemCount: 0, currentItemCount: 0, notDownloadedItemCount: 0, uploadingItemCount: 0, lastModified: nil, errorMessage: nil)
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

        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: keys)
            if values?.isDirectory == true {
                folderCount += 1
            } else {
                fileCount += 1
                let allocated = values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? values?.fileSize ?? 0
                totalBytes += Int64(allocated)
                let ext = url.pathExtension.lowercased()
                if ext == "pdf" { pdfCount += 1 }
                if IOSDocumentFormat(rawValue: ext) != nil { officeCount += 1 }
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

        return IOSStorageSummary(url: directory, exists: true, fileCount: fileCount, folderCount: folderCount, pdfCount: pdfCount, officeCount: officeCount, totalBytes: totalBytes, ubiquitousItemCount: ubiquitousItemCount, currentItemCount: currentItemCount, notDownloadedItemCount: notDownloadedItemCount, uploadingItemCount: uploadingItemCount, lastModified: lastModified, errorMessage: nil)
    }

    static func copyLocalOutputsToICloud() throws -> Int {
        let source = try IOSFileAccess.localOutputDirectory()
        let destination = try ensureICloudDirectory()
        return try copyContents(from: source, to: destination)
    }

    static func copyICloudOutputsToLocal() throws -> Int {
        let source = try ensureICloudDirectory()
        let destination = try IOSFileAccess.localOutputDirectory()
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        return try copyContents(from: source, to: destination)
    }

    static func startDownloadingICloudData() throws -> Int {
        try applyToManagedFiles(in: ensureICloudDirectory()) { url in
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
    }

    static func evictICloudDataFromLocalDisk() throws -> Int {
        try applyToManagedFiles(in: ensureICloudDirectory()) { url in
            try FileManager.default.evictUbiquitousItem(at: url)
        }
    }

    static func clearICloudData() throws -> Int {
        let directory = try ensureICloudDirectory()
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        for url in contents {
            try FileManager.default.removeItem(at: url)
        }
        return contents.count
    }

    static func clearLocalOutputs() throws -> Int {
        let directory = try IOSFileAccess.localOutputDirectory()
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        for url in contents {
            try FileManager.default.removeItem(at: url)
        }
        return contents.count
    }

    private static func copyContents(from source: URL, to destination: URL) throws -> Int {
        guard FileManager.default.fileExists(atPath: source.path) else { return 0 }
        let contents = try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        var copied = 0
        for item in contents {
            let target = uniqueDestination(for: item, in: destination)
            if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                try FileManager.default.copyItem(at: item, to: target)
            } else {
                try FileManager.default.copyItem(at: item, to: target)
            }
            copied += 1
        }
        return copied
    }

    private static func uniqueDestination(for url: URL, in folder: URL) -> URL {
        var candidate = folder.appendingPathComponent(url.lastPathComponent)
        let base = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base)-\(index)").appendingPathExtension(ext)
            index += 1
        }
        return candidate
    }

    private static func applyToManagedFiles(in directory: URL, action: (URL) throws -> Void) throws -> Int {
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        var count = 0
        for url in contents where (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true {
            try action(url)
            count += 1
        }
        return count
    }
}

enum IOSFormatters {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func dateTime(_ value: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: value)
    }
}

private struct IOSAboutItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let subtitle: String
}

private struct IOSAboutSection: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let paragraphs: [String]
}

private enum IOSAboutCopy {
    static func valueItems(_ language: IOSLanguage) -> [IOSAboutItem] {
        if language == .chinese {
            return [
                IOSAboutItem(icon: "server.rack", title: "数据中心与云计算", subtitle: "全球基础设施、云资源整合和稳定数字服务。"),
                IOSAboutItem(icon: "terminal", title: "网络与软件", subtitle: "网络管理、运维工具、企业软件与移动应用。"),
                IOSAboutItem(icon: "antenna.radiowaves.left.and.right", title: "数字通信", subtitle: "跨境连接、国际通信和移动互联网服务。"),
                IOSAboutItem(icon: "creditcard", title: "金融科技", subtitle: "数字支付、跨境结算与多币种管理。"),
                IOSAboutItem(icon: "airplane.departure", title: "国际数字服务", subtitle: "面向旅行、商务和跨境用户的数字工具。"),
                IOSAboutItem(icon: "shield.lefthalf.filled", title: "安全与隐私", subtitle: "以稳定、透明和用户自主为核心原则。")
            ]
        }
        return [
            IOSAboutItem(icon: "server.rack", title: "Data Centers", subtitle: "Global infrastructure, cloud resources, and stable digital services."),
            IOSAboutItem(icon: "terminal", title: "Network & Software", subtitle: "Network management, operations tools, enterprise software, and mobile apps."),
            IOSAboutItem(icon: "antenna.radiowaves.left.and.right", title: "Digital Communications", subtitle: "Cross-border connectivity, international communication, and mobile internet services."),
            IOSAboutItem(icon: "creditcard", title: "Fintech", subtitle: "Digital payments, cross-border settlement, and multi-currency management."),
            IOSAboutItem(icon: "airplane.departure", title: "International Services", subtitle: "Digital tools for travel, business, and cross-border users."),
            IOSAboutItem(icon: "shield.lefthalf.filled", title: "Security & Privacy", subtitle: "Stability, transparency, and user autonomy as core principles.")
        ]
    }

    static func sections(_ language: IOSLanguage) -> [IOSAboutSection] {
        if language == .chinese {
            return [
                IOSAboutSection(
                    icon: "building.2",
                    title: "公司介绍",
                    paragraphs: [
                        "VmShell INC 是一家总部位于美国的国际科技公司，专注于全球数据中心基础设施建设、云计算平台、网络技术研发、软件开发、数字通信、金融科技和国际数字服务。",
                        "公司以技术创新为核心驱动力，致力于为全球企业用户、开发者、互联网专业人士和个人用户提供稳定、安全、高效的数字基础设施与创新技术解决方案。"
                    ]
                ),
                IOSAboutSection(
                    icon: "network",
                    title: "技术与服务",
                    paragraphs: [
                        "随着全球数字经济快速发展，网络连接、数据传输、数字支付、跨境通信和国际服务已经成为现代社会的重要组成部分。",
                        "VmShell INC 长期投入数据中心建设、网络架构优化、云计算资源整合和软件产品开发，通过持续技术投入与全球化布局，为用户构建更可靠的数字服务体系。"
                    ]
                ),
                IOSAboutSection(
                    icon: "lock.shield",
                    title: "隐私、安全与未来",
                    paragraphs: [
                        "VmShell INC 坚持尊重用户隐私、优先保障数据安全、倡导开放技术。优秀技术不仅提升效率，也应赋予用户更高的自主权和选择权。",
                        "未来，公司将继续深化全球基础设施布局，强化软件开发能力，拥抱人工智能、数字通信、金融科技和国际数字服务等新兴领域，为全球用户创造更大价值。"
                    ]
                )
            ]
        }
        return [
            IOSAboutSection(
                icon: "building.2",
                title: "Company",
                paragraphs: [
                    "VmShell INC is a US-based international technology company specializing in global data center infrastructure construction, cloud computing platforms, network technology research and development, software development, digital communications, fintech, and international digital services.",
                    "The company is committed to technological innovation as its core driving force, providing stable, secure, and efficient digital infrastructure and technology solutions for global enterprise users, developers, internet professionals, and individual users."
                ]
            ),
            IOSAboutSection(
                icon: "network",
                title: "Technology and Services",
                paragraphs: [
                    "With the rapid development of the global digital economy, network connectivity, data transmission, digital payments, cross-border communications, and international services have become essential components of modern society.",
                    "VmShell INC has long been deeply involved in data center construction, network architecture optimization, cloud computing resource integration, and software product development, building a more reliable digital service system through continuous investment and a global footprint."
                ]
            ),
            IOSAboutSection(
                icon: "lock.shield",
                title: "Privacy, Security, and Future",
                paragraphs: [
                    "VmShell INC consistently adheres to the development philosophy of respecting user privacy, prioritizing data security, and advocating for open technology.",
                    "In the future, VmShell INC will continue to deepen its global infrastructure layout, strengthen software development capabilities, and embrace emerging fields such as artificial intelligence, digital communications, fintech, and international digital services."
                ]
            )
        ]
    }
}

private struct IOSRuntimeManifest: Decodable {
    let formats: [String]
    let nativeFeatures: [String]
    let nativeLibraries: [String]
}

enum IOSRuntimeBundle {
    private static let fallback = IOSRuntimeManifest(
        formats: IOSDocumentFormat.allCases.map(\.shortName),
        nativeFeatures: ["PDFKit", "Vision", "CoreText", "UIGraphicsPDFRenderer", "ZIPFoundation", "iCloud Documents"],
        nativeLibraries: ["PDFKit", "Vision", "CoreText", "UIKit", "ZIPFoundation", "UniformTypeIdentifiers"]
    )

    private static var manifest: IOSRuntimeManifest {
        guard let url = Bundle.main.url(forResource: "EngineManifest", withExtension: "json", subdirectory: "IOSRuntime"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(IOSRuntimeManifest.self, from: data) else {
            return fallback
        }
        return decoded
    }

    static var formatCount: Int { manifest.formats.count }
    static var nativeFeatureCount: Int { manifest.nativeFeatures.count }
}

enum IOSNativeEngine {
    static func run(_ action: IOSAction, files: [IOSFileItem], compareFile: IOSFileItem?, settings: IOSRunSettings) async throws -> IOSRunResult {
        let result: IOSRunResult
        switch action {
        case .convert:
            result = try await convert(files, settings: settings)
        case .compress:
            result = try compress(files, settings: settings)
        case .ocr:
            result = try await ocr(files, settings: settings)
        case .watermark:
            result = try watermark(files, settings: settings, bates: false)
        case .bates:
            result = try watermark(files, settings: settings, bates: true)
        case .redact:
            result = try redact(files, settings: settings)
        case .table:
            result = try table(files, settings: settings)
        case .compare:
            result = try compare(files, compareFile: compareFile, settings: settings)
        case .merge:
            result = try merge(files, settings: settings)
        case .pdfa:
            result = try IOSLocalDocumentEngine.archivalPDF(files.map(\.url), settings: settings)
        }
        try finalizeOutputs(result.outputs)
        return result
    }

    private static func convert(_ files: [IOSFileItem], settings: IOSRunSettings) async throws -> IOSRunResult {
        var outputs: [URL] = []
        for item in files {
            switch (item.format, settings.targetFormat) {
            case (.pdf, .txt):
                outputs.append(try exportPDFText(item.url, settings: settings))
            case (.pdf, .csv):
                outputs.append(try exportPDFTableCSV(item.url, settings: settings))
            case (.txt, .pdf), (.csv, .pdf), (.rtf, .pdf):
                outputs.append(try textLikeToPDF(item.url, settings: settings))
            case (.pdf, .pdf):
                outputs.append(try copyOutput(item.url, targetFormat: .pdf, suffix: "copy", settings: settings))
            default:
                outputs.append(try IOSLocalDocumentEngine.convert(item.url, sourceFormat: item.format, settings: settings))
            }
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func compress(_ files: [IOSFileItem], settings: IOSRunSettings) throws -> IOSRunResult {
        let outputs = try files.map { item in
            guard item.format == .pdf else { throw IOSAppError.pdfRequired }
            let output = try IOSFileAccess.outputURL(for: item.url, targetExtension: "pdf", suffix: "compressed-\(settings.compressionPreset.rawValue)", useICloud: settings.useICloudOutput)
            try rasterizePDF(item.url, output: output, preset: settings.compressionPreset, overlay: nil)
            return output
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func ocr(_ files: [IOSFileItem], settings: IOSRunSettings) async throws -> IOSRunResult {
        var outputs: [URL] = []
        for item in files {
            guard item.format == .pdf else { throw IOSAppError.pdfRequired }
            let output = try IOSFileAccess.outputURL(for: item.url, targetExtension: "pdf", suffix: "ocr", useICloud: settings.useICloudOutput)
            try await searchablePDF(input: item.url, output: output)
            outputs.append(output)
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func watermark(_ files: [IOSFileItem], settings: IOSRunSettings, bates: Bool) throws -> IOSRunResult {
        let outputs = try files.map { item in
            guard item.format == .pdf else { throw IOSAppError.pdfRequired }
            let suffix = bates ? "bates" : "watermark"
            let output = try IOSFileAccess.outputURL(for: item.url, targetExtension: "pdf", suffix: suffix, useICloud: settings.useICloudOutput)
            try drawPDF(item.url, output: output, rasterized: false) { context, pageIndex, pageCount, pageRect in
                drawHeaderFooter(context: context, pageIndex: pageIndex, pageCount: pageCount, rect: pageRect, settings: settings, bates: bates)
            }
            return output
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func redact(_ files: [IOSFileItem], settings: IOSRunSettings) throws -> IOSRunResult {
        guard !settings.redactionTerms.isEmpty else { throw IOSAppError.redactionTermsRequired }
        let outputs = try files.map { item in
            guard item.format == .pdf else { throw IOSAppError.pdfRequired }
            guard let document = PDFDocument(url: item.url) else { throw IOSAppError.invalidPDF }
            let boxes = redactionBoxes(document: document, terms: settings.redactionTerms)
            guard boxes.values.contains(where: { !$0.isEmpty }) else { throw IOSAppError.noRedactionMatches }
            let output = try IOSFileAccess.outputURL(for: item.url, targetExtension: "pdf", suffix: "redacted", useICloud: settings.useICloudOutput)
            try drawPDF(item.url, output: output, rasterized: true) { context, pageIndex, _, rect in
                UIColor.black.setFill()
                for box in boxes[pageIndex] ?? [] {
                    let converted = CGRect(
                        x: box.minX,
                        y: rect.height - box.maxY,
                        width: box.width,
                        height: box.height
                    ).insetBy(dx: -2, dy: -2)
                    context.cgContext.fill(converted)
                }
            }
            return output
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func table(_ files: [IOSFileItem], settings: IOSRunSettings) throws -> IOSRunResult {
        let outputs = try files.map { item in
            guard item.format == .pdf else { throw IOSAppError.pdfRequired }
            return try exportPDFTableCSV(item.url, settings: settings)
        }
        return IOSRunResult(outputs: outputs, report: "")
    }

    private static func compare(_ files: [IOSFileItem], compareFile: IOSFileItem?, settings: IOSRunSettings) throws -> IOSRunResult {
        guard let first = files.first, let second = compareFile else { throw IOSAppError.compareFileRequired }
        let left = try extractText(first.url)
        let right = try extractText(second.url)
        let diff = makeLineDiff(left: left, right: right, leftName: first.url.lastPathComponent, rightName: second.url.lastPathComponent)
        let output = try IOSFileAccess.outputURL(for: first.url, targetExtension: "txt", suffix: "diff", useICloud: settings.useICloudOutput)
        try diff.write(to: output, atomically: true, encoding: .utf8)
        return IOSRunResult(outputs: [output], report: diff)
    }

    private static func merge(_ files: [IOSFileItem], settings: IOSRunSettings) throws -> IOSRunResult {
        guard files.allSatisfy({ $0.format == .pdf }) else { throw IOSAppError.pdfRequired }
        let merged = PDFDocument()
        var insertionIndex = 0
        for item in files {
            guard let document = PDFDocument(url: item.url) else { continue }
            for index in 0..<document.pageCount {
                if let page = document.page(at: index) {
                    merged.insert(page, at: insertionIndex)
                    insertionIndex += 1
                }
            }
        }
        guard insertionIndex > 0 else { throw IOSAppError.invalidPDF }
        let base = files.first?.url ?? URL(fileURLWithPath: "VmShellPDF")
        let output = try IOSFileAccess.outputURL(for: base, targetExtension: "pdf", suffix: "merged", useICloud: settings.useICloudOutput)
        guard merged.write(to: output) else { throw IOSAppError.writeFailed }
        return IOSRunResult(outputs: [output], report: "")
    }

    private static func exportPDFText(_ url: URL, settings: IOSRunSettings) throws -> URL {
        let text = try extractPDFText(url)
        let output = try IOSFileAccess.outputURL(for: url, targetExtension: "txt", suffix: "text", useICloud: settings.useICloudOutput)
        try text.write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    private static func textLikeToPDF(_ url: URL, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: url, targetExtension: "pdf", suffix: "converted", useICloud: settings.useICloudOutput)
        let attributed = try attributedText(from: url)
        try writeAttributedPDF(attributed, to: output)
        return output
    }

    private static func copyOutput(_ url: URL, targetFormat: IOSDocumentFormat, suffix: String, settings: IOSRunSettings) throws -> URL {
        let output = try IOSFileAccess.outputURL(for: url, targetExtension: targetFormat.shortName, suffix: suffix, useICloud: settings.useICloudOutput)
        if FileManager.default.fileExists(atPath: output.path) {
            try FileManager.default.removeItem(at: output)
        }
        try FileManager.default.copyItem(at: url, to: output)
        return output
    }

    private static func extractText(_ url: URL) throws -> String {
        switch IOSDocumentFormat.from(url) {
        case .pdf:
            return try extractPDFText(url)
        case .txt, .csv:
            return try String(contentsOf: url, encoding: .utf8)
        case .rtf:
            let data = try Data(contentsOf: url)
            return try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil).string
        default:
            throw IOSAppError.localEngineFailed("This document type cannot be compared as plain text locally yet.")
        }
    }

    private static func extractPDFText(_ url: URL) throws -> String {
        _ = try PDFiumBootstrap.pageCount(for: url, password: nil)
        guard let document = PDFDocument(url: url) else { throw IOSAppError.invalidPDF }
        var text = ""
        for index in 0..<document.pageCount {
            text += document.page(at: index)?.string ?? ""
            text += "\n\n"
        }
        return text
    }

    private static func finalizeOutputs(_ outputs: [URL]) throws {
        for url in outputs where url.pathExtension.lowercased() == "pdf" {
            try validatePDF(url)
            try linearizePDF(url)
            try validatePDF(url)
        }
    }

    private static func validatePDF(_ url: URL) throws {
        try PDFiumBootstrap.ensureInitialized()
        try VMSQPDFBridge.validateDocument(atPath: url.path)
        _ = try PDFiumBootstrap.pageCount(for: url, password: nil)
    }

    private static func linearizePDF(_ url: URL) throws {
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-linearized")
            .appendingPathExtension("pdf")
        if FileManager.default.fileExists(atPath: temp.path) {
            try FileManager.default.removeItem(at: temp)
        }
        try VMSQPDFBridge.linearizeDocument(atPath: url.path, outputPath: temp.path)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.moveItem(at: temp, to: url)
    }

    private static func exportPDFTableCSV(_ url: URL, settings: IOSRunSettings) throws -> URL {
        let text = try extractPDFText(url)
        let rows = text
            .components(separatedBy: .newlines)
            .map { line in
                splitTableColumns(line.trimmingCharacters(in: .whitespaces))
            }
            .filter { $0.count > 1 }
        let csv = rows.map { row in row.map(csvEscape).joined(separator: ",") }.joined(separator: "\n")
        let output = try IOSFileAccess.outputURL(for: url, targetExtension: "csv", suffix: "tables", useICloud: settings.useICloudOutput)
        try (csv.isEmpty ? text : csv).write(to: output, atomically: true, encoding: .utf8)
        return output
    }

    private static func csvEscape(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n")
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return needsQuotes ? "\"\(escaped)\"" : escaped
    }

    private static func splitTableColumns(_ line: String) -> [String] {
        guard !line.isEmpty else { return [] }
        let pattern = #"\t|\s{2,}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return [line]
        }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return regex
            .stringByReplacingMatches(in: line, range: range, withTemplate: "\u{1F}")
            .split(separator: "\u{1F}")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func attributedText(from url: URL) throws -> NSAttributedString {
        let format = IOSDocumentFormat.from(url)
        if format == .rtf {
            let data = try Data(contentsOf: url)
            return try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        }

        let text = try String(contentsOf: url, encoding: .utf8)
        let font = UIFont.preferredFont(forTextStyle: .body)
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.label])
    }

    private static func writeAttributedPDF(_ attributed: NSAttributedString, to output: URL) throws {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        try renderer.writePDF(to: output) { context in
            var range = CFRange(location: 0, length: 0)
            repeat {
                context.beginPage()
                let path = CGMutablePath()
                path.addRect(pageRect.insetBy(dx: 42, dy: 48))
                let frame = CTFramesetterCreateFrame(framesetter, range, path, nil)
                CTFrameDraw(frame, context.cgContext)
                let visible = CTFrameGetVisibleStringRange(frame)
                if visible.length == 0 { break }
                range.location += visible.length
            } while range.location < attributed.length
        }
    }

    private static func rasterizePDF(_ input: URL, output: URL, preset: IOSCompressionPreset, overlay: ((UIGraphicsPDFRendererContext, Int, Int, CGRect) -> Void)?) throws {
        try drawPDF(input, output: output, rasterized: true, preset: preset, overlay: overlay)
    }

    private static func drawPDF(
        _ input: URL,
        output: URL,
        rasterized: Bool,
        preset: IOSCompressionPreset = .archive,
        overlay: ((UIGraphicsPDFRendererContext, Int, Int, CGRect) -> Void)?
    ) throws {
        guard let document = PDFDocument(url: input), document.pageCount > 0, let firstPage = document.page(at: 0) else {
            throw IOSAppError.invalidPDF
        }
        let pageRect = normalized(firstPage.bounds(for: .mediaBox))
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        try renderer.writePDF(to: output) { context in
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                context.beginPage()
                if rasterized {
                    let image = render(page: page, scale: preset.scale)
                    image.jpegData(compressionQuality: preset.jpegQuality).flatMap(UIImage.init(data:))?.draw(in: pageRect)
                } else {
                    context.cgContext.saveGState()
                    context.cgContext.translateBy(x: 0, y: pageRect.height)
                    context.cgContext.scaleBy(x: 1, y: -1)
                    page.draw(with: .mediaBox, to: context.cgContext)
                    context.cgContext.restoreGState()
                }
                overlay?(context, index, document.pageCount, pageRect)
            }
        }
    }

    private static func render(page: PDFPage, scale: CGFloat) -> UIImage {
        let bounds = normalized(page.bounds(for: .mediaBox))
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.saveGState()
            context.cgContext.scaleBy(x: scale, y: scale)
            context.cgContext.translateBy(x: 0, y: bounds.height)
            context.cgContext.scaleBy(x: 1, y: -1)
            page.draw(with: .mediaBox, to: context.cgContext)
            context.cgContext.restoreGState()
        }
    }

    private static func normalized(_ rect: CGRect) -> CGRect {
        CGRect(x: 0, y: 0, width: max(1, rect.width), height: max(1, rect.height))
    }

    private static func drawHeaderFooter(
        context: UIGraphicsPDFRendererContext,
        pageIndex: Int,
        pageCount: Int,
        rect: CGRect,
        settings: IOSRunSettings,
        bates: Bool
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 15),
            .foregroundColor: UIColor.systemBlue.withAlphaComponent(0.72),
            .paragraphStyle: paragraph
        ]
        let watermark = settings.watermarkText.isEmpty ? "VmShellPDF" : settings.watermarkText
        NSString(string: watermark).draw(in: CGRect(x: 60, y: rect.midY - 16, width: rect.width - 120, height: 34), withAttributes: attrs)

        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: UIColor.secondaryLabel
        ]
        let footer = bates ? "\(settings.batesPrefix)-\(String(format: "%06d", pageIndex + 1))" : "Page \(pageIndex + 1) / \(pageCount)"
        NSString(string: footer).draw(at: CGPoint(x: 38, y: rect.height - 32), withAttributes: footerAttrs)
    }

    private static func redactionBoxes(document: PDFDocument, terms: [String]) -> [Int: [CGRect]] {
        var boxes: [Int: [CGRect]] = [:]
        for term in terms {
            for selection in document.findString(term, withOptions: [.caseInsensitive]) {
                for page in selection.pages {
                    let index = document.index(for: page)
                    let rect = selection.bounds(for: page)
                    if rect.width > 0, rect.height > 0 {
                        boxes[index, default: []].append(rect)
                    }
                }
            }
        }
        return boxes
    }

    private static func searchablePDF(input: URL, output: URL) async throws {
        guard let document = PDFDocument(url: input), document.pageCount > 0, let first = document.page(at: 0) else {
            throw IOSAppError.invalidPDF
        }
        let pageRect = normalized(first.bounds(for: .mediaBox))
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let recognizedPages = try await recognizePages(document: document)

        try renderer.writePDF(to: output) { context in
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                context.beginPage()
                render(page: page, scale: 2.0).draw(in: pageRect)
                drawInvisibleText(recognizedPages[index] ?? [], in: pageRect)
            }
        }
    }

    private static func recognizePages(document: PDFDocument) async throws -> [Int: [IOSRecognizedText]] {
        var pages: [Int: [IOSRecognizedText]] = [:]
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: index), let cgImage = render(page: page, scale: 2.0).cgImage else { continue }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            pages[index] = observations.compactMap { observation in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                return IOSRecognizedText(text: candidate.string, box: observation.boundingBox)
            }
            await Task.yield()
        }
        return pages
    }

    private static func drawInvisibleText(_ lines: [IOSRecognizedText], in rect: CGRect) {
        let color = UIColor.black.withAlphaComponent(0.01)
        for line in lines {
            let box = CGRect(
                x: line.box.minX * rect.width,
                y: (1 - line.box.maxY) * rect.height,
                width: line.box.width * rect.width,
                height: line.box.height * rect.height
            )
            let fontSize = max(4, min(18, box.height * 0.8))
            NSString(string: line.text).draw(in: box, withAttributes: [
                .font: UIFont.systemFont(ofSize: fontSize),
                .foregroundColor: color
            ])
        }
    }

    private static func makeLineDiff(left: String, right: String, leftName: String, rightName: String) -> String {
        let leftLines = left.components(separatedBy: .newlines)
        let rightLines = right.components(separatedBy: .newlines)
        var report = "VmShellPDF Document Diff\nLeft: \(leftName)\nRight: \(rightName)\n\n"
        let maxCount = max(leftLines.count, rightLines.count)
        for index in 0..<maxCount {
            let a = index < leftLines.count ? leftLines[index] : ""
            let b = index < rightLines.count ? rightLines[index] : ""
            if a == b {
                report += "  \(a)\n"
            } else {
                if !a.isEmpty { report += "- \(a)\n" }
                if !b.isEmpty { report += "+ \(b)\n" }
            }
        }
        return report
    }
}

enum IOSFileAccess {
    static func copyIntoWorkspace(_ url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        let folder = try workspaceFolder()
        let destination = uniqueURL(in: folder, name: url.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    static func outputURL(for input: URL, targetExtension: String, suffix: String, useICloud: Bool) throws -> URL {
        let base = input.deletingPathExtension().lastPathComponent
        return try outputURL(named: "\(base)-\(suffix)", extension: targetExtension, useICloud: useICloud)
    }

    static func outputURL(named name: String, extension ext: String, useICloud: Bool) throws -> URL {
        let folder = try outputFolder(useICloud: useICloud)
        return uniqueURL(in: folder, name: "\(name).\(ext)")
    }

    private static func workspaceFolder() throws -> URL {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Workspace", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func iCloudOutputDirectory() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents/VmShellPDF", isDirectory: true)
    }

    static func localOutputDirectory() throws -> URL {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func outputFolder(useICloud: Bool) throws -> URL {
        if useICloud, let ubiquity = FileManager.default.url(forUbiquityContainerIdentifier: nil) {
            let folder = ubiquity.appendingPathComponent("Documents/VmShellPDF", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }
        return try localOutputDirectory()
    }

    private static func uniqueURL(in folder: URL, name: String) -> URL {
        var candidate = folder.appendingPathComponent(name)
        let base = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base)-\(index)").appendingPathExtension(ext)
            index += 1
        }
        return candidate
    }
}

struct IOSFileItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    var format: IOSDocumentFormat { IOSDocumentFormat.from(url) }
}

struct IOSRunSettings {
    var targetFormat: IOSDocumentFormat
    var compressionPreset: IOSCompressionPreset
    var watermarkText: String
    var redactionTerms: [String]
    var batesPrefix: String
    var useICloudOutput: Bool
    var officePassword: String?
}

struct IOSRunResult {
    var outputs: [URL]
    var report: String
}

struct IOSRecognizedText {
    var text: String
    var box: CGRect
}

enum IOSImporterMode: Identifiable {
    case primary
    case compare
    var id: String { String(describing: self) }
}

enum IOSAppTab: String, CaseIterable, Identifiable {
    case workspace
    case scan
    case settings
    case about

    var id: String { rawValue }
}

enum IOSAppLanguage: String, CaseIterable, Identifiable {
    case system
    case english
    case simplifiedChinese
    case traditionalChinese

    var id: String { rawValue }

    func title(_ language: IOSLanguage) -> String {
        switch (self, language) {
        case (.system, .chinese): "跟随系统"
        case (.english, .chinese): "English"
        case (.simplifiedChinese, .chinese): "简体中文"
        case (.traditionalChinese, .chinese): "繁體中文"
        case (.system, .english): "System"
        case (.english, .english): "English"
        case (.simplifiedChinese, .english): "Simplified Chinese"
        case (.traditionalChinese, .english): "Traditional Chinese"
        }
    }
}

enum IOSAppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    func title(_ language: IOSLanguage) -> String {
        switch (self, language) {
        case (.system, .chinese): "系统"
        case (.light, .chinese): "浅色"
        case (.dark, .chinese): "深色"
        case (.system, .english): "System"
        case (.light, .english): "Light"
        case (.dark, .english): "Dark"
        }
    }
}

enum IOSLanguage {
    case english
    case chinese
}

enum IOSDocumentFormat: String, CaseIterable, Identifiable {
    case doc
    case docx
    case xls
    case xlsx
    case ppt
    case pptx
    case txt
    case pdf
    case odt
    case ods
    case odp
    case csv
    case rtf

    var id: String { rawValue }
    var shortName: String { rawValue }

    var displayName: String {
        switch self {
        case .doc: "Word 97-2003"
        case .docx: "Word"
        case .xls: "Excel 97-2003"
        case .xlsx: "Excel"
        case .ppt: "PowerPoint 97-2003"
        case .pptx: "PowerPoint"
        case .txt: "Text"
        case .pdf: "PDF"
        case .odt: "OpenDocument Text"
        case .ods: "OpenDocument Sheet"
        case .odp: "OpenDocument Slides"
        case .csv: "CSV"
        case .rtf: "Rich Text"
        }
    }

    var symbol: String {
        switch self {
        case .pdf: "doc.richtext.fill"
        case .doc, .docx, .odt, .rtf, .txt: "doc.text.fill"
        case .xls, .xlsx, .ods, .csv: "tablecells.fill"
        case .ppt, .pptx, .odp: "chart.bar.doc.horizontal.fill"
        }
    }

    var color: Color {
        switch self {
        case .pdf: .red
        case .doc, .docx, .odt, .rtf, .txt: .blue
        case .xls, .xlsx, .ods, .csv: .green
        case .ppt, .pptx, .odp: .orange
        }
    }

    var utType: UTType {
        switch self {
        case .pdf: .pdf
        case .txt: .plainText
        case .csv: .commaSeparatedText
        case .rtf: .rtf
        default: UTType(filenameExtension: rawValue) ?? .data
        }
    }

    static func from(_ url: URL) -> IOSDocumentFormat {
        IOSDocumentFormat(rawValue: url.pathExtension.lowercased()) ?? .pdf
    }
}

enum IOSCompressionPreset: String, CaseIterable, Identifiable {
    case screen
    case print
    case archive

    var id: String { rawValue }
    var scale: CGFloat {
        switch self {
        case .screen: 1.0
        case .print: 1.45
        case .archive: 2.0
        }
    }
    var jpegQuality: CGFloat {
        switch self {
        case .screen: 0.42
        case .print: 0.68
        case .archive: 0.84
        }
    }

    func title(_ language: IOSLanguage) -> String {
        switch (self, language) {
        case (.screen, .chinese): "屏幕"
        case (.print, .chinese): "打印"
        case (.archive, .chinese): "归档"
        case (.screen, .english): "Screen"
        case (.print, .english): "Print"
        case (.archive, .english): "Archive"
        }
    }
}

enum IOSAction: String, CaseIterable, Identifiable {
    case convert
    case compress
    case ocr
    case pdfa
    case watermark
    case bates
    case redact
    case table
    case compare
    case merge

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .convert: "arrow.left.arrow.right"
        case .compress: "arrow.down.forward.and.arrow.up.backward"
        case .ocr: "text.viewfinder"
        case .pdfa: "archivebox"
        case .watermark: "character.textbox"
        case .bates: "number.square"
        case .redact: "rectangle.fill.on.rectangle.fill"
        case .table: "tablecells"
        case .compare: "arrow.triangle.branch"
        case .merge: "doc.on.doc"
        }
    }

    var color: Color {
        switch self {
        case .convert: .blue
        case .compress: .teal
        case .ocr: .purple
        case .pdfa: .brown
        case .watermark: .indigo
        case .bates: .cyan
        case .redact: .red
        case .table: .green
        case .compare: .orange
        case .merge: .mint
        }
    }

    func title(_ language: IOSLanguage) -> String {
        switch (self, language) {
        case (.convert, .chinese): "格式互转"
        case (.compress, .chinese): "PDF 压缩"
        case (.ocr, .chinese): "OCR 搜索"
        case (.pdfa, .chinese): "PDF/A"
        case (.watermark, .chinese): "水印页码"
        case (.bates, .chinese): "Bates 编号"
        case (.redact, .chinese): "永久遮盖"
        case (.table, .chinese): "表格提取"
        case (.compare, .chinese): "文档对比"
        case (.merge, .chinese): "PDF 合并"
        case (.convert, .english): "Convert"
        case (.compress, .english): "Compress"
        case (.ocr, .english): "OCR"
        case (.pdfa, .english): "PDF/A"
        case (.watermark, .english): "Watermark"
        case (.bates, .english): "Bates"
        case (.redact, .english): "Redact"
        case (.table, .english): "Tables"
        case (.compare, .english): "Compare"
        case (.merge, .english): "Merge"
        }
    }

    func subtitle(_ language: IOSLanguage) -> String {
        switch (self, language) {
        case (.convert, .chinese): "PDF、Office、OpenDocument 本机互转"
        case (.compress, .chinese): "屏幕、打印、归档预设"
        case (.ocr, .chinese): "Vision 中文/英文识别"
        case (.pdfa, .chinese): "完整归档引擎输出"
        case (.watermark, .chinese): "水印、页眉页脚、页码"
        case (.bates, .chinese): "法务编号输出"
        case (.redact, .chinese): "按敏感词不可逆栅格化"
        case (.table, .chinese): "PDF 文本表格转 CSV"
        case (.compare, .chinese): "选择第二个文件生成差异"
        case (.merge, .chinese): "批量 PDF 合并"
        case (.convert, .english): "Native PDF, Office, and OpenDocument conversion"
        case (.compress, .english): "Screen, print, archive presets"
        case (.ocr, .english): "Vision Chinese/English OCR"
        case (.pdfa, .english): "Full archival engine output"
        case (.watermark, .english): "Watermark, header, footer, page numbers"
        case (.bates, .english): "Legal Bates numbering"
        case (.redact, .english): "Irreversible term redaction"
        case (.table, .english): "PDF text tables to CSV"
        case (.compare, .english): "Pick a second file for diff"
        case (.merge, .english): "Merge PDF batches"
        }
    }
}

enum IOSAppError: LocalizedError {
    case pdfRequired
    case invalidPDF
    case writeFailed
    case redactionTermsRequired
    case noRedactionMatches
    case compareFileRequired
    case localEngineFailed(String)

    var errorDescription: String? {
        switch self {
        case .pdfRequired:
            "This action requires PDF input."
        case .invalidPDF:
            "The PDF could not be opened."
        case .writeFailed:
            "The output file could not be written."
        case .redactionTermsRequired:
            "Enter one or more redaction terms separated by commas."
        case .noRedactionMatches:
            "No matching text was found for redaction."
        case .compareFileRequired:
            "Choose a second document before running Compare."
        case .localEngineFailed(let message):
            message
        }
    }
}

enum IOSTheme {
    static let accent = Color(red: 0.10, green: 0.35, blue: 0.82)
    static let background = LinearGradient(
        colors: [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.93, green: 0.95, blue: 0.99)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let panel = Color(.systemBackground)
    static let border = Color(red: 0.30, green: 0.45, blue: 0.72).opacity(0.12)
}

enum IOSCopy {
    static func heroSubtitle(_ language: IOSLanguage) -> String {
        language == .chinese ? "移动端 PDF 与办公文档处理工具" : "Mobile PDF and office document toolkit"
    }
    static func workspace(_ language: IOSLanguage) -> String { language == .chinese ? "工作台" : "Workbench" }
    static func scan(_ language: IOSLanguage) -> String { language == .chinese ? "扫描" : "Scan" }
    static func about(_ language: IOSLanguage) -> String { language == .chinese ? "关于" : "About" }
    static func scanTitle(_ language: IOSLanguage) -> String { language == .chinese ? "连续拍照生成 PDF" : "Continuous Camera to PDF" }
    static func scanSubtitle(_ language: IOSLanguage) -> String { language == .chinese ? "自动识别纸张边缘、裁切周围环境影像，并生成本机 PDF。" : "Detect page edges, remove surrounding background, and generate an on-device PDF." }
    static func documentCamera(_ language: IOSLanguage) -> String { language == .chinese ? "文档相机" : "Document Camera" }
    static func scanMessage(_ language: IOSLanguage) -> String {
        language == .chinese
            ? "使用 iOS 原生文档扫描器连续拍摄多页文档。系统会自动寻找纸张边缘、校正文档透视、裁掉桌面/背景等周围环境画面，然后 VmShellPDF 在本机增强图像并写入 PDF。"
            : "Use the native iOS document scanner to capture multiple pages. iOS detects page edges, corrects perspective, crops desk/background surroundings, and VmShellPDF enhances the pages locally before writing a PDF."
    }
    static func startContinuousScan(_ language: IOSLanguage) -> String { language == .chinese ? "开始连续扫描" : "Start Continuous Scan" }
    static func cameraUnavailable(_ language: IOSLanguage) -> String { language == .chinese ? "此模拟器或设备不支持文档相机。真机可使用连续扫描。" : "Document camera is unavailable on this simulator or device. It is available on supported iPhone hardware." }
    static func generatingPDF(_ language: IOSLanguage) -> String { language == .chinese ? "正在生成 PDF..." : "Generating PDF..." }
    static func scanResult(_ language: IOSLanguage) -> String { language == .chinese ? "扫描结果" : "Scan Result" }
    static func noScanPages(_ language: IOSLanguage) -> String { language == .chinese ? "没有扫描页面。" : "No scanned pages." }
    static func scanFinished(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已生成 \(count) 页扫描 PDF" : "Generated a \(count)-page scanned PDF" }
    static func settingsTitle(_ language: IOSLanguage) -> String { language == .chinese ? "设置" : "Settings" }
    static func settingsSubtitle(_ language: IOSLanguage) -> String { language == .chinese ? "语言、主题、iCloud、隐私和本地运行时管理。" : "Language, theme, iCloud, privacy, and local runtime management." }
    static func application(_ language: IOSLanguage) -> String { language == .chinese ? "应用" : "Application" }
    static func language(_ language: IOSLanguage) -> String { language == .chinese ? "语言" : "Language" }
    static func theme(_ language: IOSLanguage) -> String { language == .chinese ? "主题" : "Theme" }
    static func iCloudManagement(_ language: IOSLanguage) -> String { language == .chinese ? "iCloud 数据管理" : "iCloud Data Management" }
    static func availability(_ language: IOSLanguage) -> String { language == .chinese ? "可用状态" : "Availability" }
    static func readyValue(_ language: IOSLanguage) -> String { language == .chinese ? "可用" : "Ready" }
    static func unavailable(_ language: IOSLanguage) -> String { language == .chinese ? "不可用" : "Unavailable" }
    static func cloudFiles(_ language: IOSLanguage) -> String { language == .chinese ? "云端文件" : "Cloud Files" }
    static func cloudSize(_ language: IOSLanguage) -> String { language == .chinese ? "云端容量" : "Cloud Size" }
    static func localOutput(_ language: IOSLanguage) -> String { language == .chinese ? "本地输出" : "Local Output" }
    static func pdfFiles(_ language: IOSLanguage) -> String { language == .chinese ? "PDF 文件" : "PDF Files" }
    static func pendingDownloads(_ language: IOSLanguage) -> String { language == .chinese ? "待下载项目" : "Pending Downloads" }
    static func iCloudContainer(_ language: IOSLanguage) -> String { language == .chinese ? "iCloud 容器" : "iCloud Container" }
    static func localOutputFolder(_ language: IOSLanguage) -> String { language == .chinese ? "本地输出文件夹" : "Local Output Folder" }
    static func rescanned(_ language: IOSLanguage) -> String { language == .chinese ? "已重新扫描数据。" : "Data rescanned." }
    static func defaultICloud(_ language: IOSLanguage) -> String { language == .chinese ? "默认输出已切换到 iCloud。" : "Default output changed to iCloud." }
    static func defaultLocal(_ language: IOSLanguage) -> String { language == .chinese ? "默认输出已切换到本地。" : "Default output changed to local storage." }
    static func useICloud(_ language: IOSLanguage) -> String { language == .chinese ? "使用 iCloud" : "Use iCloud" }
    static func useLocal(_ language: IOSLanguage) -> String { language == .chinese ? "使用本地" : "Use Local" }
    static func iCloudFolderReady(_ language: IOSLanguage) -> String { language == .chinese ? "iCloud 文件夹已准备好。" : "iCloud folder is ready." }
    static func createICloudFolder(_ language: IOSLanguage) -> String { language == .chinese ? "创建 iCloud 文件夹" : "Create iCloud Folder" }
    static func copyLocalToICloud(_ language: IOSLanguage) -> String { language == .chinese ? "复制本地到 iCloud" : "Copy Local to iCloud" }
    static func copyICloudToLocal(_ language: IOSLanguage) -> String { language == .chinese ? "复制 iCloud 到本地" : "Copy iCloud to Local" }
    static func copiedLocalToICloud(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已复制 \(count) 个本地项目到 iCloud。" : "Copied \(count) local item(s) to iCloud." }
    static func copiedICloudToLocal(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已复制 \(count) 个 iCloud 项目到本地。" : "Copied \(count) iCloud item(s) to local storage." }
    static func downloadCloud(_ language: IOSLanguage) -> String { language == .chinese ? "下载云端文件" : "Download Cloud Files" }
    static func downloadRequested(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已请求下载 \(count) 个项目。" : "Requested download for \(count) item(s)." }
    static func releaseCache(_ language: IOSLanguage) -> String { language == .chinese ? "释放本机缓存" : "Free Local Cache" }
    static func cacheReleased(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已释放 \(count) 个项目的本机缓存。" : "Released local cache for \(count) item(s)." }
    static func clearICloud(_ language: IOSLanguage) -> String { language == .chinese ? "清空 iCloud 输出" : "Clear iCloud Output" }
    static func clearLocal(_ language: IOSLanguage) -> String { language == .chinese ? "清空本地输出" : "Clear Local Output" }
    static func clearICloudConfirm(_ language: IOSLanguage) -> String { language == .chinese ? "清空 iCloud 输出？" : "Clear iCloud Output?" }
    static func clearICloudMessage(_ language: IOSLanguage) -> String { language == .chinese ? "这会删除应用 iCloud 输出文件夹中的文件，并同步该删除。" : "This removes files from the app's iCloud output folder and syncs the deletion." }
    static func removedFromICloud(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已从 iCloud 输出中移除 \(count) 个项目。" : "Removed \(count) item(s) from iCloud output." }
    static func clearedLocalOutputs(_ language: IOSLanguage, count: Int) -> String { language == .chinese ? "已从本地输出目录删除 \(count) 个项目。" : "Removed \(count) item(s) from local output." }
    static func cancel(_ language: IOSLanguage) -> String { language == .chinese ? "取消" : "Cancel" }
    static func privacyLocal(_ language: IOSLanguage) -> String { language == .chinese ? "PDF 与办公格式处理默认在本机沙盒内完成。" : "PDF and office document processing runs inside the local app sandbox by default." }
    static func privacyICloud(_ language: IOSLanguage) -> String { language == .chinese ? "iCloud 仅用于你选择的输出文件同步和存储。" : "iCloud is only used for output file sync and storage when you choose it." }
    static func privacyNoRemote(_ language: IOSLanguage) -> String { language == .chinese ? "iOS 版本没有远程转换服务器入口。" : "The iOS version has no remote conversion server entry point." }
    static func aboutSubtitle(_ language: IOSLanguage) -> String { language == .chinese ? "可信赖的全球数字基础设施、软件技术、数字通信与金融科技创新公司。" : "A trusted global innovator in digital infrastructure, software technology, digital communications, and fintech services." }
    static func aboutBeliefTitle(_ language: IOSLanguage) -> String { language == .chinese ? "VmShell INC 坚信：" : "VmShell INC firmly believes:" }
    static func formats(_ language: IOSLanguage) -> String { language == .chinese ? "格式" : "formats" }
    static func native(_ language: IOSLanguage) -> String { language == .chinese ? "本机能力" : "native" }
    static func local(_ language: IOSLanguage) -> String { language == .chinese ? "本机处理" : "local" }
    static func on(_ language: IOSLanguage) -> String { language == .chinese ? "开启" : "On" }
    static func off(_ language: IOSLanguage) -> String { language == .chinese ? "关闭" : "Off" }
    static func files(_ language: IOSLanguage) -> String { language == .chinese ? "文件" : "Files" }
    static func outputs(_ language: IOSLanguage) -> String { language == .chinese ? "输出" : "Outputs" }
    static func documents(_ language: IOSLanguage) -> String { language == .chinese ? "文档" : "Documents" }
    static func importFiles(_ language: IOSLanguage) -> String { language == .chinese ? "导入" : "Import" }
    static func emptyTitle(_ language: IOSLanguage) -> String { language == .chinese ? "选择文件开始" : "Choose files to start" }
    static func emptyMessage(_ language: IOSLanguage) -> String { language == .chinese ? "支持 PDF、Word、Excel、PowerPoint、OpenDocument、CSV、RTF、TXT。" : "Supports PDF, Word, Excel, PowerPoint, OpenDocument, CSV, RTF, and TXT." }
    static func ready(_ language: IOSLanguage) -> String { language == .chinese ? "准备就绪" : "Ready" }
    static func chooseFiles(_ language: IOSLanguage) -> String { language == .chinese ? "请先导入文件。" : "Import files first." }
    static func selected(_ count: Int, _ language: IOSLanguage) -> String { language == .chinese ? "已导入 \(count) 个文件" : "Imported \(count) file(s)" }
    static func compareReady(_ language: IOSLanguage) -> String { language == .chinese ? "对比文件已选择" : "Compare file selected" }
    static func targetFormat(_ language: IOSLanguage) -> String { language == .chinese ? "目标格式" : "Target format" }
    static func tools(_ language: IOSLanguage) -> String { language == .chinese ? "工具" : "Tools" }
    static func compression(_ language: IOSLanguage) -> String { language == .chinese ? "压缩" : "Compression" }
    static func watermarkPlaceholder(_ language: IOSLanguage) -> String { language == .chinese ? "水印文字" : "Watermark text" }
    static func redactionPlaceholder(_ language: IOSLanguage) -> String { language == .chinese ? "要遮盖的敏感词，逗号分隔" : "Redaction terms, comma separated" }
    static func batesPlaceholder(_ language: IOSLanguage) -> String { language == .chinese ? "Bates 前缀" : "Bates prefix" }
    static func results(_ language: IOSLanguage) -> String { language == .chinese ? "结果" : "Results" }
    static func clear(_ language: IOSLanguage) -> String { language == .chinese ? "清空" : "Clear" }
    static func noOutputs(_ language: IOSLanguage) -> String { language == .chinese ? "输出文件会显示在这里。" : "Output files will appear here." }
    static func runCompare(_ language: IOSLanguage) -> String { language == .chinese ? "开始对比" : "Run Compare" }
    static func engineTitle(_ language: IOSLanguage) -> String { language == .chinese ? "本机原生引擎" : "On-Device Native Engine" }
    static func engineMessage(_ language: IOSLanguage) -> String {
        language == .chinese
            ? "全部在本机处理：PDFKit、Vision、CoreText、UIKit PDF Renderer 与 ZIPFoundation 已打包进 iOS App，用于 PDF、OCR、压缩、遮盖、Office OpenXML 和 OpenDocument 处理。"
            : "Everything runs on device: PDFKit, Vision, CoreText, UIKit PDF Renderer, and ZIPFoundation are bundled into the iOS app for PDF, OCR, compression, redaction, Office OpenXML, and OpenDocument processing."
    }
    static func configure(_ language: IOSLanguage) -> String { language == .chinese ? "配置" : "Configure" }
    static func output(_ language: IOSLanguage) -> String { language == .chinese ? "输出" : "Output" }
    static func iCloudOutput(_ language: IOSLanguage) -> String { language == .chinese ? "输出到 iCloud Drive" : "Output to iCloud Drive" }
    static func runtime(_ language: IOSLanguage) -> String { language == .chinese ? "本地运行时" : "Local Runtime" }
    static func runtimeSummary(_ language: IOSLanguage, formats: Int, native: Int) -> String {
        language == .chinese
            ? "已随包包含 iOS 原生处理清单：\(formats) 种格式、\(native) 项本地能力；所有转换默认在本机沙盒内完成。"
            : "Bundled iOS runtime manifest: \(formats) formats and \(native) native capabilities. Conversions run inside the local app sandbox by default."
    }
    static func settings(_ language: IOSLanguage) -> String { language == .chinese ? "设置" : "Settings" }
    static func done(_ language: IOSLanguage) -> String { language == .chinese ? "完成" : "Done" }
    static func running(_ action: IOSAction, _ language: IOSLanguage) -> String { language == .chinese ? "正在执行：\(action.title(language))" : "Running \(action.title(language))" }
    static func finished(_ count: Int, _ language: IOSLanguage) -> String { language == .chinese ? "完成，生成 \(count) 个文件" : "Finished with \(count) output(s)" }
}
