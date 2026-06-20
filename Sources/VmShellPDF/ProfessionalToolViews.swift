import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BatchConvertToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var sourceURLs: [URL] = []
    @State private var target: ConversionFormat = .pdf
    @State private var retryFailed = true

    var body: some View {
        ToolChrome(icon: PDFTool.batch.icon, titleKey: .batch) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button { chooseFiles() } label: {
                        Label(L10n.text(.chooseFile, settings.resolvedLanguage), systemImage: "doc.badge.plus")
                    }
                    Button { chooseFolder() } label: {
                        Label(L10n.text(.chooseFolder, settings.resolvedLanguage), systemImage: "folder.badge.plus")
                    }
                    Spacer()
                    Text("\(sourceURLs.count)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Picker(L10n.text(.targetFormat, settings.resolvedLanguage), selection: $target) {
                    ForEach(ConversionFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                }

                Toggle(L10n.text(.retryFailed, settings.resolvedLanguage), isOn: $retryFailed)

                EngineStatusPanel()

                ActionButton(titleKey: .run, icon: "play.rectangle", disabled: sourceURLs.isEmpty) {
                    perform(store: store) {
                        let output = try store.outputDirectory(preference: settings.storagePreference)
                        let report = try BatchConversionService.convert(inputs: sourceURLs, target: target, outputDirectory: output, retryFailed: retryFailed)
                        store.complete(url: report.reportURL, label: "\(report.succeededCount) done, \(report.failedCount) failed")
                    }
                }
            }
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ConversionFormat.pickerExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            sourceURLs = panel.urls
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let folder = panel.url {
            sourceURLs = BatchConversionService.discoverFiles(in: folder)
        }
    }
}

struct OCRToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var useEnglish = true
    @State private var useSimplifiedChinese = true
    @State private var useTraditionalChinese = true
    @State private var deskew = true
    @State private var clean = true

    var body: some View {
        ToolChrome(icon: PDFTool.ocr.icon, titleKey: .ocr) {
            Toggle("English", isOn: $useEnglish)
            Toggle("简体中文", isOn: $useSimplifiedChinese)
            Toggle("繁體中文", isOn: $useTraditionalChinese)
            Toggle("Deskew", isOn: $deskew)
            Toggle("Clean", isOn: $clean)
            EngineStatusPanel(ids: ["ocrmypdf", "tesseract"])

            ActionButton(titleKey: .searchablePDF, icon: "text.viewfinder", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.ocrSearchablePDF(
                        input: file.url,
                        outputDirectory: output,
                        languages: languages,
                        deskew: deskew,
                        clean: clean
                    )
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }

    private var languages: String {
        var values: [String] = []
        if useEnglish { values.append("eng") }
        if useSimplifiedChinese { values.append("chi_sim") }
        if useTraditionalChinese { values.append("chi_tra") }
        return values.isEmpty ? "eng" : values.joined(separator: "+")
    }
}

struct CompressToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var preset: PDFCompressionPreset = .print

    var body: some View {
        ToolChrome(icon: PDFTool.compress.icon, titleKey: .compress) {
            Picker("", selection: $preset) {
                ForEach(PDFCompressionPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            EngineStatusPanel(ids: ["ghostscript"])

            ActionButton(titleKey: .run, icon: "arrow.down.forward.and.arrow.up.backward", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.compress(input: file.url, preset: preset, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct PDFAToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore

    var body: some View {
        ToolChrome(icon: PDFTool.pdfA.icon, titleKey: .pdfA) {
            EngineStatusPanel(ids: ["ocrmypdf", "ghostscript"])
            ActionButton(titleKey: .pdfArchive, icon: "archivebox", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.makePDFA(input: file.url, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct StampToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var watermark = "CONFIDENTIAL"
    @State private var header = ""
    @State private var footer = ""
    @State private var includePageNumbers = true
    @State private var batesPrefix = "VMSHELL"
    @State private var batesStart = 1

    var body: some View {
        ToolChrome(icon: PDFTool.stamp.icon, titleKey: .stamp) {
            TextField(L10n.text(.watermark, settings.resolvedLanguage), text: $watermark)
                .textFieldStyle(.roundedBorder)
            TextField(L10n.text(.header, settings.resolvedLanguage), text: $header)
                .textFieldStyle(.roundedBorder)
            TextField(L10n.text(.footer, settings.resolvedLanguage), text: $footer)
                .textFieldStyle(.roundedBorder)
            Toggle(L10n.text(.pageNumbers, settings.resolvedLanguage), isOn: $includePageNumbers)
            HStack {
                TextField(L10n.text(.batesPrefix, settings.resolvedLanguage), text: $batesPrefix)
                    .textFieldStyle(.roundedBorder)
                Stepper("\(batesStart)", value: $batesStart, in: 1...999999)
            }

            ActionButton(titleKey: .run, icon: "number.square", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.stamp(
                        input: file.url,
                        options: StampOptions(
                            watermark: watermark,
                            header: header,
                            footer: footer,
                            includePageNumbers: includePageNumbers,
                            batesPrefix: batesPrefix,
                            batesStart: batesStart
                        ),
                        outputDirectory: output
                    )
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct RedactToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var query = ""

    var body: some View {
        ToolChrome(icon: PDFTool.redact.icon, titleKey: .redact) {
            TextField(L10n.text(.redactionText, settings.resolvedLanguage), text: $query)
                .textFieldStyle(.roundedBorder)
            ActionButton(titleKey: .run, icon: "rectangle.fill.on.rectangle.fill", disabled: store.files.isEmpty || query.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.redactText(input: file.url, query: query, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct TableExtractToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var outputFormat: TableOutputFormat = .xlsx

    var body: some View {
        ToolChrome(icon: PDFTool.tables.icon, titleKey: .tables) {
            Picker(L10n.text(.tableOutput, settings.resolvedLanguage), selection: $outputFormat) {
                ForEach(TableOutputFormat.allCases) { format in
                    Text(format.rawValue.uppercased()).tag(format)
                }
            }
            .pickerStyle(.segmented)
            EngineStatusPanel(ids: ["python"])
            ActionButton(titleKey: .run, icon: "tablecells", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.extractTables(input: file.url, format: outputFormat, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct FormsToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var signer = ""

    var body: some View {
        ToolChrome(icon: PDFTool.forms.icon, titleKey: .forms) {
            TextField(L10n.text(.signer, settings.resolvedLanguage), text: $signer)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button {
                    perform(store: store) {
                        let file = try store.singleSelectedFile()
                        let output = try store.outputDirectory(preference: settings.storagePreference)
                        let url = try ProfessionalPDFService.formFieldReport(input: file.url, outputDirectory: output)
                        store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                    }
                } label: {
                    Label(L10n.text(.formReport, settings.resolvedLanguage), systemImage: "list.bullet.rectangle")
                }
                .disabled(store.files.isEmpty)

                Button {
                    perform(store: store) {
                        let file = try store.singleSelectedFile()
                        let output = try store.outputDirectory(preference: settings.storagePreference)
                        let url = try ProfessionalPDFService.flattenAnnotations(input: file.url, outputDirectory: output)
                        store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                    }
                } label: {
                    Label(L10n.text(.flatten, settings.resolvedLanguage), systemImage: "square.stack.3d.down.right")
                }
                .disabled(store.files.isEmpty)
            }

            ActionButton(titleKey: .run, icon: "signature", disabled: store.files.isEmpty || signer.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.addSignatureText(input: file.url, signer: signer, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }
}

struct CompareToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var secondURL: URL?

    var body: some View {
        ToolChrome(icon: PDFTool.compare.icon, titleKey: .compare) {
            HStack {
                Button { chooseSecondFile() } label: {
                    Label(L10n.text(.secondFile, settings.resolvedLanguage), systemImage: "doc.badge.plus")
                }
                Text(secondURL?.lastPathComponent ?? L10n.text(.allFiles, settings.resolvedLanguage))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }

            ActionButton(titleKey: .run, icon: "doc.text.magnifyingglass", disabled: store.files.isEmpty || secondURL == nil) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.compareDocuments(left: file.url, right: secondURL!, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }

    private func chooseSecondFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ConversionFormat.pickerExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK {
            secondURL = panel.url
        }
    }
}

struct QualityPreviewToolView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var convertedURL: URL?

    var body: some View {
        ToolChrome(icon: PDFTool.quality.icon, titleKey: .quality) {
            HStack {
                Button { chooseConvertedFile() } label: {
                    Label(L10n.text(.secondFile, settings.resolvedLanguage), systemImage: "doc.badge.plus")
                }
                Text(convertedURL?.lastPathComponent ?? L10n.text(.allFiles, settings.resolvedLanguage))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            EngineStatusPanel(ids: ["poppler"])
            ActionButton(titleKey: .run, icon: "checklist", disabled: store.files.isEmpty) {
                perform(store: store) {
                    let file = try store.singleSelectedFile()
                    let output = try store.outputDirectory(preference: settings.storagePreference)
                    let url = try ProfessionalPDFService.qualityReport(original: file.url, converted: convertedURL, outputDirectory: output)
                    store.complete(url: url, label: L10n.text(.success, settings.resolvedLanguage))
                }
            }
        }
    }

    private func chooseConvertedFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ConversionFormat.pickerExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK {
            convertedURL = panel.url
        }
    }
}

struct PrivacyToolView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        ToolChrome(icon: PDFTool.privacy.icon, titleKey: .privacy) {
            VStack(alignment: .leading, spacing: 12) {
                Label(L10n.text(.privacyMode, settings.resolvedLanguage), systemImage: "checkmark.shield")
                    .font(.headline)
                Text("Default: local-only processing. Cloud conversion is not enabled. Every network or cloud workflow must be explicitly surfaced before execution.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                EngineStatusPanel()
            }
        }
    }
}

private struct EngineStatusPanel: View {
    var ids: [String]? = nil

    private var rows: [EngineCapability] {
        let all = EngineRegistry.capabilities
        guard let ids else { return all }
        return all.filter { ids.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(EngineRegistry.statusSummary, systemImage: "cpu")
                .font(.headline)
            ForEach(rows) { capability in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: capability.isAvailable ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(capability.isAvailable ? .green : .red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(capability.name)
                            .font(.callout.weight(.medium))
                        Text(capability.executable ?? capability.purpose)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
        .padding(12)
        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
    }
}
