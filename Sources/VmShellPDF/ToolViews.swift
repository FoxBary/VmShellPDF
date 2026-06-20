import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ToolChrome<Content: View>: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    let icon: String
    let titleKey: L10nKey
    let content: Content

    init(icon: String, titleKey: L10nKey, @ViewBuilder content: () -> Content) {
        self.icon = icon
        self.titleKey = titleKey
        self.content = content()
    }

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ToolHeroHeader(
                        icon: icon,
                        title: L10n.text(titleKey, language),
                        subtitle: toolSubtitle(titleKey, language: language)
                    )

                    content
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }

            StatusBar()
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.bar)
        }
        .background(settings.palette.panel)
    }
}

private struct StatusBar: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        HStack {
            switch store.message {
            case .idle:
                Label(L10n.text(.ready, settings.resolvedLanguage), systemImage: "checkmark.circle")
                    .foregroundStyle(settings.palette.positive)
            case .success(let text):
                Label(text, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(settings.palette.positive)
            case .failure(let text):
                Label(text, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
            Spacer()
            if let url = store.lastOutputURL {
                Text(url.lastPathComponent)
                    .lineLimit(1)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct LibrarySummaryView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.library.icon, titleKey: .library) {
            VStack(alignment: .leading, spacing: 14) {
                MetricRow(title: L10n.text(.documents, settings.resolvedLanguage), value: "\(store.files.count)", icon: "doc.richtext")
                MetricRow(title: L10n.text(.selected, settings.resolvedLanguage), value: "\(store.selection.count)", icon: "checkmark.circle")
                MetricRow(
                    title: L10n.text(.storage, settings.resolvedLanguage),
                    value: storageStatus,
                    icon: settings.storagePreference == .iCloud ? "icloud" : "internaldrive"
                )
            }
        }
    }

    private var storageStatus: String {
        if settings.storagePreference == .iCloud {
            return StorageManager.isICloudAvailable
                ? L10n.text(.iCloudAvailable, settings.resolvedLanguage)
                : L10n.text(.iCloudUnavailable, settings.resolvedLanguage)
        }
        return L10n.text(.localStorage, settings.resolvedLanguage)
    }
}

struct UniversalConvertToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var sourceURL: URL?
    @State private var target: ConversionFormat = .pdf
    @State private var isConverting = false

    var body: some View {
        ToolChrome(icon: PDFTool.convert.icon, titleKey: .convert) {
            VStack(alignment: .leading, spacing: 16) {
                VmShellSection(
                    title: L10n.text(.sourceFile, settings.resolvedLanguage),
                    subtitle: localizedToolText(
                        settings.resolvedLanguage,
                        en: "Import a PDF, Office, OpenDocument, text, CSV, or RTF file.",
                        zhHans: "导入 PDF、Office、OpenDocument、文本、CSV 或 RTF 文件。",
                        zhHant: "匯入 PDF、Office、OpenDocument、文字、CSV 或 RTF 檔案。"
                    ),
                    icon: "tray.and.arrow.down"
                ) {
                    HStack(spacing: 14) {
                        FormatIcon(format: sourceURL.flatMap { ConversionFormat.from(url: $0) } ?? .pdf, size: 58)
                            .opacity(sourceURL == nil ? 0.45 : 1)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(sourceURL?.lastPathComponent ?? L10n.text(.allFiles, settings.resolvedLanguage))
                                .lineLimit(2)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(sourceURL == nil ? .secondary : .primary)
                            Text(sourceDetail)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            chooseSource()
                        } label: {
                            Label(L10n.text(.chooseFile, settings.resolvedLanguage), systemImage: "doc.badge.plus")
                        }
                        .controlSize(.large)
                    }
                }

                VmShellSection(
                    title: L10n.text(.targetFormat, settings.resolvedLanguage),
                    subtitle: localizedToolText(
                        settings.resolvedLanguage,
                        en: "Every supported suffix has a visual format card. Pick one target for this conversion.",
                        zhHans: "每一种支持的后缀都有独立格式图标。请选择本次转换的目标格式。",
                        zhHant: "每一種支援的副檔名都有獨立格式圖示。請選擇本次轉換的目標格式。"
                    ),
                    icon: "square.grid.3x3"
                ) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 184), spacing: 12)], spacing: 12) {
                        ForEach(ConversionFormat.allCases) { format in
                            FormatTile(format: format, isSelected: target == format) {
                                target = format
                            }
                        }
                    }
                }

                VmShellSection(
                    title: L10n.text(.conversionEngine, settings.resolvedLanguage),
                    subtitle: localizedToolText(
                        settings.resolvedLanguage,
                        en: "Local-first conversion uses bundled engines when present, then falls back to installed system engines.",
                        zhHans: "本地优先转换：优先使用 App 包内引擎，再回退到系统已安装引擎。",
                        zhHant: "本機優先轉換：優先使用 App 包內引擎，再回退到系統已安裝引擎。"
                    ),
                    icon: "cpu"
                ) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                        ForEach(conversionEngineRows) { row in
                            HStack(spacing: 9) {
                                Image(systemName: row.isReady ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(row.isReady ? settings.palette.positive : .red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.name)
                                        .font(.callout.weight(.semibold))
                                    Text(row.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }

                ActionButton(
                    titleKey: .run,
                    icon: isConverting ? "hourglass" : "arrow.left.arrow.right",
                    disabled: sourceURL == nil || isConverting
                ) {
                    convert()
                }
            }
        }
    }

    private func chooseSource() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ConversionFormat.pickerExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        if panel.runModal() == .OK {
            sourceURL = panel.url
            if let format = panel.url.flatMap(ConversionFormat.from(url:)), format != .pdf {
                target = .pdf
            }
        }
    }

    private func convert() {
        guard let sourceURL else { return }
        isConverting = true
        perform(store: store) {
            let output = try store.outputDirectory(preference: settings.storagePreference)
            let url = try UniversalConversionService.convert(input: sourceURL, target: target, outputDirectory: output)
            store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
        }
            isConverting = false
    }

    private var sourceDetail: String {
        guard let sourceURL else {
            return localizedToolText(
                settings.resolvedLanguage,
                en: "No source file selected.",
                zhHans: "尚未选择源文件。",
                zhHant: "尚未選擇來源檔案。"
            )
        }
        if let format = ConversionFormat.from(url: sourceURL) {
            return "\(format.displayName) -> \(target.displayName)"
        }
        return sourceURL.pathExtension.uppercased()
    }

    private var conversionEngineRows: [ConversionEngineRow] {
        let names: [(String, String)] = [
            ("libreoffice", "LibreOffice"),
            ("python", "Python"),
            ("pandoc", "Pandoc")
        ]
        let capabilities = Dictionary(uniqueKeysWithValues: EngineRegistry.capabilities.map { ($0.id, $0) })
        return names.map { id, name in
            let capability = capabilities[id]
            return ConversionEngineRow(
                id: id,
                name: name,
                isReady: capability?.isAvailable == true,
                detail: capability?.isAvailable == true
                    ? localizedToolText(settings.resolvedLanguage, en: "Ready", zhHans: "就绪", zhHant: "就緒")
                    : localizedToolText(settings.resolvedLanguage, en: "Missing", zhHans: "缺失", zhHant: "缺失")
            )
        }
    }
}

private struct ConversionEngineRow: Identifiable {
    let id: String
    let name: String
    let isReady: Bool
    let detail: String
}

private struct MetricRow: View {
    @EnvironmentObject private var settings: AppSettings
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(settings.palette.accent)
                .frame(width: 24)
            Text(title)
            Spacer()
            Text(value)
                .font(.callout.monospacedDigit().weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct MergeToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.merge.icon, titleKey: .merge) {
            ActionButton(titleKey: .run, icon: "arrow.triangle.merge", disabled: store.selectedFiles().count < 2) {
                perform(store: store) {
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.merge(store.selectedFiles(), outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct SplitToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.split.icon, titleKey: .split) {
            ActionButton(titleKey: .run, icon: "scissors", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let urls = try PDFOperations.split(file, outputDirectory: output)
                    store.complete(urls: urls, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct RotateToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var degrees = 90

    var body: some View {
        ToolChrome(icon: PDFTool.rotate.icon, titleKey: .rotate) {
            Picker("", selection: $degrees) {
                Text(L10n.text(.clockwise, settings.resolvedLanguage)).tag(90)
                Text(L10n.text(.counterclockwise, settings.resolvedLanguage)).tag(-90)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ActionButton(titleKey: .run, icon: "rotate.right", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.rotate(file, degrees: degrees, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct ExtractToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var ranges = ""

    var body: some View {
        ToolChrome(icon: PDFTool.extract.icon, titleKey: .extract) {
            TextField(L10n.text(.pageRangesPlaceholder, settings.resolvedLanguage), text: $ranges)
                .textFieldStyle(.roundedBorder)
                .font(.title3.monospacedDigit())

            ActionButton(titleKey: .run, icon: "rectangle.stack.badge.minus", disabled: store.files.isEmpty || ranges.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.extract(file, rangeText: ranges, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct ImageToPDFToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var imageURLs: [URL] = []

    var body: some View {
        ToolChrome(icon: PDFTool.imageToPDF.icon, titleKey: .imageToPDF) {
            HStack {
                Button {
                    imageURLs = store.importImages()
                } label: {
                    Label(L10n.text(.chooseImages, settings.resolvedLanguage), systemImage: "photo.badge.plus")
                }
                Text("\(imageURLs.count)")
                    .foregroundStyle(.secondary)
            }

            ActionButton(titleKey: .run, icon: "doc.badge.plus", disabled: imageURLs.isEmpty) {
                perform(store: store) {
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.imagesToPDF(imageURLs, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct PDFToImageToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.pdfToImage.icon, titleKey: .pdfToImage) {
            ActionButton(titleKey: .run, icon: "photo", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let urls = try PDFOperations.exportPNG(file, outputDirectory: output)
                    store.complete(urls: urls, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct ProtectToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var password = ""
    @State private var ownerPassword = ""

    var body: some View {
        ToolChrome(icon: PDFTool.protect.icon, titleKey: .protect) {
            SecureField(L10n.text(.password, settings.resolvedLanguage), text: $password)
                .textFieldStyle(.roundedBorder)
            SecureField(L10n.text(.ownerPassword, settings.resolvedLanguage), text: $ownerPassword)
                .textFieldStyle(.roundedBorder)

            ActionButton(titleKey: .run, icon: "lock", disabled: store.files.isEmpty || password.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.protect(file, password: password, ownerPassword: ownerPassword, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct UnlockToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var password = ""

    var body: some View {
        ToolChrome(icon: PDFTool.unlock.icon, titleKey: .unlock) {
            SecureField(L10n.text(.password, settings.resolvedLanguage), text: $password)
                .textFieldStyle(.roundedBorder)

            ActionButton(titleKey: .run, icon: "lock.open", disabled: store.files.isEmpty || password.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.unlock(file, password: password, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct MetadataToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.metadata.icon, titleKey: .metadata) {
            ActionButton(titleKey: .metadataReport, icon: "text.page", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try PDFOperations.metadataReport(file, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct ActionButton: View {
    @EnvironmentObject private var settings: AppSettings
    let titleKey: L10nKey
    let icon: String
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(L10n.text(titleKey, settings.resolvedLanguage), systemImage: icon)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .disabled(disabled)
    }
}

@MainActor
func perform(store: DocumentStore, _ operation: () throws -> Void) {
    do {
        try operation()
    } catch {
        store.fail(error)
    }
}
