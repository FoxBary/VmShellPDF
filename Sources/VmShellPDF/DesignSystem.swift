import SwiftUI

func localizedToolText(_ language: AppLanguage, en: String, zhHans: String, zhHant: String) -> String {
    switch language {
    case .simplifiedChinese:
        return zhHans
    case .traditionalChinese:
        return zhHant
    case .english, .system:
        return en
    }
}

func toolSubtitle(_ key: L10nKey, language: AppLanguage) -> String {
    switch key {
    case .library:
        return localizedToolText(language, en: "Manage imported files and conversion outputs.", zhHans: "管理导入文件与转换输出。", zhHant: "管理匯入檔案與轉換輸出。")
    case .convert:
        return localizedToolText(language, en: "Convert PDF, Office, OpenDocument, text, CSV, and RTF formats.", zhHans: "转换 PDF、Office、OpenDocument、文本、CSV 和 RTF 格式。", zhHant: "轉換 PDF、Office、OpenDocument、文字、CSV 和 RTF 格式。")
    case .batch:
        return localizedToolText(language, en: "Import folders, retry failures, and export conversion reports.", zhHans: "导入文件夹、失败重试，并导出转换报告。", zhHant: "匯入資料夾、失敗重試，並匯出轉換報告。")
    case .ocr:
        return localizedToolText(language, en: "Create searchable scanned PDFs with Chinese and English OCR.", zhHans: "用中英文 OCR 将扫描件转成可搜索 PDF。", zhHant: "用中英文 OCR 將掃描件轉成可搜尋 PDF。")
    case .compress:
        return localizedToolText(language, en: "Compress PDFs for screen, print, or archive workflows.", zhHans: "按屏幕、打印或归档场景压缩 PDF。", zhHant: "按螢幕、列印或歸檔場景壓縮 PDF。")
    case .privacy:
        return localizedToolText(language, en: "Inspect local engines and keep processing local by default.", zhHans: "检查本地引擎，并默认保持本机处理。", zhHant: "檢查本機引擎，並預設保持本機處理。")
    case .settings:
        return localizedToolText(language, en: "Language, theme, storage, and iCloud data management.", zhHans: "语言、主题、存储和 iCloud 数据管理。", zhHant: "語言、主題、儲存和 iCloud 資料管理。")
    case .about:
        return localizedToolText(language, en: "Company profile and contact information.", zhHans: "公司介绍与联系信息。", zhHant: "公司介紹與聯絡資訊。")
    default:
        return localizedToolText(language, en: "Professional local document and PDF tools.", zhHans: "专业本地文档与 PDF 工具。", zhHant: "專業本機文件與 PDF 工具。")
    }
}

extension ConversionFormat {
    var shortLabel: String {
        fileExtension.uppercased()
    }

    var familyName: String {
        switch self {
        case .pdf: "PDF"
        case .doc, .docx: "Word"
        case .xls, .xlsx: "Excel"
        case .ppt, .pptx: "PowerPoint"
        case .txt: "Text"
        case .odt: "OpenDocument Text"
        case .ods: "OpenDocument Sheet"
        case .odp: "OpenDocument Slides"
        case .csv: "CSV"
        case .rtf: "Rich Text"
        }
    }

    var capabilityNote: String {
        switch self {
        case .pdf: "Portable document"
        case .doc: "Legacy Word"
        case .docx: "Modern Word"
        case .xls: "Legacy spreadsheet"
        case .xlsx: "Modern spreadsheet"
        case .ppt: "Legacy slides"
        case .pptx: "Modern slides"
        case .txt: "Plain text"
        case .odt: "Open text"
        case .ods: "Open sheet"
        case .odp: "Open slides"
        case .csv: "Tabular data"
        case .rtf: "Formatted text"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: "doc.richtext.fill"
        case .doc, .docx: "doc.text.fill"
        case .xls, .xlsx, .csv, .ods: "tablecells.fill"
        case .ppt, .pptx, .odp: "rectangle.on.rectangle.angled.fill"
        case .txt: "text.alignleft"
        case .odt, .rtf: "doc.plaintext.fill"
        }
    }

    var tint: Color {
        switch self {
        case .pdf:
            Color(red: 0.84, green: 0.08, blue: 0.10)
        case .doc, .docx:
            Color(red: 0.05, green: 0.34, blue: 0.72)
        case .xls, .xlsx, .csv, .ods:
            Color(red: 0.05, green: 0.50, blue: 0.24)
        case .ppt, .pptx, .odp:
            Color(red: 0.84, green: 0.30, blue: 0.11)
        case .txt:
            Color(red: 0.38, green: 0.43, blue: 0.48)
        case .odt:
            Color(red: 0.10, green: 0.50, blue: 0.62)
        case .rtf:
            Color(red: 0.45, green: 0.28, blue: 0.70)
        }
    }
}

struct FormatIcon: View {
    let format: ConversionFormat
    var size: CGFloat = 46

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(format.tint.opacity(0.13))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(format.tint.opacity(0.35), lineWidth: 1)
                )

            VStack(spacing: 2) {
                Image(systemName: format.systemImage)
                    .font(.system(size: max(15, size * 0.34), weight: .semibold))
                    .foregroundStyle(format.tint)
                Text(format.shortLabel)
                    .font(.system(size: max(9, size * 0.21), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .frame(height: max(15, size * 0.30))
                    .background(format.tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(format.displayName)
    }
}

struct FormatTile: View {
    let format: ConversionFormat
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                FormatIcon(format: format, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(format.shortLabel)
                        .font(.headline.weight(.semibold))
                    Text(format.familyName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(format.capabilityNote)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(format.tint)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? format.tint : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(format.displayName)
    }
}

struct VmShellSection<Content: View>: View {
    let title: String
    let subtitle: String?
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ToolHeroHeader: View {
    @EnvironmentObject private var settings: AppSettings
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(settings.palette.accent)
                .frame(width: 48, height: 48)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}
