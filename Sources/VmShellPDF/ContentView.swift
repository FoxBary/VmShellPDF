import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var selectedTool: PDFTool = .library

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        NavigationSplitView {
            SidebarView(selectedTool: $selectedTool)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } content: {
            LibraryView()
                .navigationSplitViewColumnWidth(min: 310, ideal: 360)
        } detail: {
            ToolDetailView(tool: selectedTool)
                .frame(minWidth: 480)
        }
        .navigationTitle(L10n.text(.appTitle, language))
        .toolbar {
            ToolbarItemGroup {
                Button {
                    store.importFiles()
                } label: {
                    Label(L10n.text(.importFiles, language), systemImage: "plus")
                }

                Button {
                    store.clear()
                } label: {
                    Label(L10n.text(.clear, language), systemImage: "trash")
                }
                .disabled(store.files.isEmpty)

                Button {
                    store.openLastOutput()
                } label: {
                    Label(L10n.text(.openOutput, language), systemImage: "folder")
                }
                .disabled(store.lastOutputURL == nil)
            }
        }
        .onAppear {
            selectedTool = .library
        }
    }
}

private struct SidebarView: View {
    @EnvironmentObject private var settings: AppSettings
    @Binding var selectedTool: PDFTool

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        List(PDFTool.allCases, selection: Binding<PDFTool?>(
            get: { selectedTool },
            set: { selectedTool = $0 ?? .library }
        )) { tool in
            Label(L10n.text(tool.titleKey, language), systemImage: tool.icon)
                .tag(tool)
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(settings.palette.sidebar)
    }
}

private struct LibraryView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: DocumentStore
    @State private var isDropTarget = false

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Label(L10n.text(.documents, language), systemImage: "tray.full")
                        .font(.headline)
                    Spacer()
                    Text("\(store.files.count)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(localizedToolText(language, en: "Drag files here or import from Finder.", zhHans: "拖入文件，或从 Finder 导入。", zhHant: "拖入檔案，或從 Finder 匯入。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            if store.files.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 46, weight: .regular))
                        .foregroundStyle(settings.palette.accent)
                    VStack(spacing: 4) {
                        Text(L10n.text(.dragFiles, language))
                            .font(.headline)
                        Text(localizedToolText(language, en: "PDF, Office, OpenDocument, images, text, CSV and RTF are supported.", zhHans: "支持 PDF、Office、OpenDocument、图片、文本、CSV 和 RTF。", zhHant: "支援 PDF、Office、OpenDocument、圖片、文字、CSV 和 RTF。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    Button {
                        store.importFiles()
                    } label: {
                        Label(L10n.text(.importFiles, language), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $store.selection) {
                    ForEach(store.files) { file in
                        FileRow(file: file)
                            .tag(file.id)
                    }
                }
                .listStyle(.inset)
            }
        }
        .background(settings.palette.panel)
        .dropDestination(for: URL.self) { urls, _ in
            store.add(urls: urls)
            return true
        } isTargeted: { value in
            isDropTarget = value
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(settings.palette.accent, lineWidth: 3)
                    .padding(8)
            }
        }
    }
}

private struct FileRow: View {
    @EnvironmentObject private var settings: AppSettings
    let file: PDFFile

    private var language: AppLanguage { settings.resolvedLanguage }

    var body: some View {
        HStack(spacing: 12) {
            FormatIcon(format: ConversionFormat.from(url: file.url) ?? .pdf, size: 38)
                .overlay(alignment: .topTrailing) {
                    if file.isEncrypted {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(settings.palette.warning, in: Circle())
                            .offset(x: 4, y: -4)
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(file.fileName)
                    .lineLimit(1)
                    .font(.callout.weight(.medium))
                HStack(spacing: 8) {
                    Text("\(file.pageCount) \(L10n.text(.pages, language))")
                    Text((ConversionFormat.from(url: file.url) ?? .pdf).shortLabel)
                    if file.isEncrypted {
                        Text(L10n.text(.encrypted, language))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct ToolDetailView: View {
    let tool: PDFTool

    var body: some View {
        switch tool {
        case .library:
            LibrarySummaryView()
        case .convert:
            UniversalConvertToolView()
        case .merge:
            MergeToolView()
        case .split:
            SplitToolView()
        case .rotate:
            RotateToolView()
        case .extract:
            ExtractToolView()
        case .imageToPDF:
            ImageToPDFToolView()
        case .pdfToImage:
            PDFToImageToolView()
        case .batch:
            BatchConvertToolView()
        case .ocr:
            OCRToolView()
        case .compress:
            CompressToolView()
        case .pdfA:
            PDFAToolView()
        case .stamp:
            StampToolView()
        case .redact:
            RedactToolView()
        case .tables:
            TableExtractToolView()
        case .forms:
            FormsToolView()
        case .compare:
            CompareToolView()
        case .quality:
            QualityPreviewToolView()
        case .privacy:
            PrivacyToolView()
        case .protect:
            ProtectToolView()
        case .unlock:
            UnlockToolView()
        case .metadata:
            MetadataToolView()
        case .settings:
            SettingsView()
        case .about:
            AboutView()
        }
    }
}
