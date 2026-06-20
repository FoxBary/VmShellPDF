import Foundation

enum L10nKey: String {
    case appTitle
    case library
    case convert
    case merge
    case split
    case rotate
    case extract
    case imageToPDF
    case pdfToImage
    case batch
    case ocr
    case compress
    case pdfA
    case stamp
    case redact
    case tables
    case forms
    case compare
    case quality
    case privacy
    case protect
    case unlock
    case metadata
    case settings
    case about
    case importFiles
    case clear
    case openOutput
    case output
    case documents
    case pages
    case encrypted
    case ready
    case selected
    case allFiles
    case run
    case chooseFile
    case sourceFile
    case targetFormat
    case conversionEngine
    case sourceToTarget
    case dependencyMissing
    case chooseImages
    case clockwise
    case counterclockwise
    case pageRanges
    case pageRangesPlaceholder
    case password
    case ownerPassword
    case theme
    case language
    case storage
    case localStorage
    case iCloudStorage
    case iCloudAvailable
    case iCloudUnavailable
    case system
    case english
    case simplifiedChinese
    case traditionalChinese
    case light
    case dark
    case graphite
    case ocean
    case forest
    case success
    case failed
    case noPDF
    case needTwoPDFs
    case needOnePDF
    case needPassword
    case dragFiles
    case metadataReport
    case installNote
    case chooseFolder
    case retryFailed
    case engineStatus
    case watermark
    case header
    case footer
    case pageNumbers
    case batesPrefix
    case redactionText
    case secondFile
    case tableOutput
    case formReport
    case flatten
    case signer
    case searchablePDF
    case pdfArchive
    case privacyMode
}

struct L10n {
    static func text(_ key: L10nKey, _ language: AppLanguage) -> String {
        switch language {
        case .simplifiedChinese:
            return zhHans[key] ?? en[key] ?? key.rawValue
        case .traditionalChinese:
            return zhHant[key] ?? zhHans[key] ?? en[key] ?? key.rawValue
        case .english, .system:
            return en[key] ?? key.rawValue
        }
    }

    private static let en: [L10nKey: String] = [
        .appTitle: "VmShellPDF",
        .library: "Library",
        .convert: "Convert",
        .merge: "Merge",
        .split: "Split",
        .rotate: "Rotate",
        .extract: "Extract",
        .imageToPDF: "Images to PDF",
        .pdfToImage: "PDF to PNG",
        .batch: "Batch Convert",
        .ocr: "OCR",
        .compress: "Compress",
        .pdfA: "PDF/A",
        .stamp: "Watermark & Bates",
        .redact: "Redact",
        .tables: "Extract Tables",
        .forms: "Forms & Sign",
        .compare: "Compare",
        .quality: "Quality Preview",
        .privacy: "Privacy",
        .protect: "Protect",
        .unlock: "Unlock",
        .metadata: "Metadata",
        .settings: "Settings",
        .about: "About",
        .importFiles: "Import",
        .clear: "Clear",
        .openOutput: "Open Output",
        .output: "Output",
        .documents: "Documents",
        .pages: "pages",
        .encrypted: "encrypted",
        .ready: "Ready",
        .selected: "Selected",
        .allFiles: "All files",
        .run: "Run",
        .chooseFile: "Choose File",
        .sourceFile: "Source File",
        .targetFormat: "Target Format",
        .conversionEngine: "Conversion engine",
        .sourceToTarget: "Source to target",
        .dependencyMissing: "Missing dependency",
        .chooseImages: "Choose Images",
        .clockwise: "Clockwise",
        .counterclockwise: "Counterclockwise",
        .pageRanges: "Page Ranges",
        .pageRangesPlaceholder: "1-3, 5, 8-10",
        .password: "Password",
        .ownerPassword: "Owner password",
        .theme: "Theme",
        .language: "Language",
        .storage: "Storage",
        .localStorage: "Local",
        .iCloudStorage: "iCloud",
        .iCloudAvailable: "iCloud ready",
        .iCloudUnavailable: "iCloud unavailable",
        .system: "System",
        .english: "English",
        .simplifiedChinese: "简体中文",
        .traditionalChinese: "繁體中文",
        .light: "Light",
        .dark: "Dark",
        .graphite: "Graphite",
        .ocean: "Ocean",
        .forest: "Forest",
        .success: "Done",
        .failed: "Failed",
        .noPDF: "Import a PDF first.",
        .needTwoPDFs: "Select at least two PDFs.",
        .needOnePDF: "Select one PDF.",
        .needPassword: "Enter a password.",
        .dragFiles: "Drop PDFs or images here",
        .metadataReport: "Metadata report",
        .installNote: "Local install build",
        .chooseFolder: "Choose Folder",
        .retryFailed: "Retry failed files",
        .engineStatus: "Engine Status",
        .watermark: "Watermark",
        .header: "Header",
        .footer: "Footer",
        .pageNumbers: "Page numbers",
        .batesPrefix: "Bates prefix",
        .redactionText: "Text to redact",
        .secondFile: "Second file",
        .tableOutput: "Table output",
        .formReport: "Field report",
        .flatten: "Flatten",
        .signer: "Signer",
        .searchablePDF: "Searchable PDF",
        .pdfArchive: "Archive PDF/A",
        .privacyMode: "Local privacy mode"
    ]

    private static let zhHans: [L10nKey: String] = [
        .appTitle: "VmShellPDF",
        .library: "文件库",
        .convert: "格式互转",
        .merge: "合并",
        .split: "拆分",
        .rotate: "旋转",
        .extract: "提取",
        .imageToPDF: "图片转 PDF",
        .pdfToImage: "PDF 转 PNG",
        .batch: "批量转换",
        .ocr: "OCR 识别",
        .compress: "压缩",
        .pdfA: "PDF/A 归档",
        .stamp: "水印与编号",
        .redact: "涂黑",
        .tables: "提取表格",
        .forms: "表单与签名",
        .compare: "文档对比",
        .quality: "质量预览",
        .privacy: "隐私模式",
        .protect: "加密",
        .unlock: "解密",
        .metadata: "元数据",
        .settings: "设置",
        .about: "关于",
        .importFiles: "导入",
        .clear: "清空",
        .openOutput: "打开输出",
        .output: "输出",
        .documents: "文档",
        .pages: "页",
        .encrypted: "已加密",
        .ready: "就绪",
        .selected: "已选",
        .allFiles: "全部文件",
        .run: "执行",
        .chooseFile: "选择文件",
        .sourceFile: "源文件",
        .targetFormat: "目标格式",
        .conversionEngine: "转换引擎",
        .sourceToTarget: "源格式到目标格式",
        .dependencyMissing: "缺少转换引擎",
        .chooseImages: "选择图片",
        .clockwise: "顺时针",
        .counterclockwise: "逆时针",
        .pageRanges: "页码范围",
        .pageRangesPlaceholder: "1-3, 5, 8-10",
        .password: "密码",
        .ownerPassword: "所有者密码",
        .theme: "主题",
        .language: "语言",
        .storage: "存储",
        .localStorage: "本地",
        .iCloudStorage: "iCloud",
        .iCloudAvailable: "iCloud 可用",
        .iCloudUnavailable: "iCloud 不可用",
        .system: "跟随系统",
        .english: "English",
        .simplifiedChinese: "简体中文",
        .traditionalChinese: "繁體中文",
        .light: "浅色",
        .dark: "深色",
        .graphite: "石墨",
        .ocean: "海洋",
        .forest: "森林",
        .success: "完成",
        .failed: "失败",
        .noPDF: "请先导入 PDF。",
        .needTwoPDFs: "请选择至少两个 PDF。",
        .needOnePDF: "请选择一个 PDF。",
        .needPassword: "请输入密码。",
        .dragFiles: "拖入 PDF 或图片",
        .metadataReport: "元数据报告",
        .installNote: "本机测试构建",
        .chooseFolder: "选择文件夹",
        .retryFailed: "失败重试",
        .engineStatus: "引擎状态",
        .watermark: "水印",
        .header: "页眉",
        .footer: "页脚",
        .pageNumbers: "页码",
        .batesPrefix: "Bates 编号前缀",
        .redactionText: "要涂黑的文字",
        .secondFile: "第二个文件",
        .tableOutput: "表格输出",
        .formReport: "字段报告",
        .flatten: "扁平化",
        .signer: "签名人",
        .searchablePDF: "可搜索 PDF",
        .pdfArchive: "归档 PDF/A",
        .privacyMode: "本地隐私模式"
    ]

    private static let zhHant: [L10nKey: String] = [
        .library: "檔案庫",
        .convert: "格式互轉",
        .merge: "合併",
        .split: "拆分",
        .rotate: "旋轉",
        .extract: "擷取",
        .imageToPDF: "圖片轉 PDF",
        .pdfToImage: "PDF 轉 PNG",
        .batch: "批次轉換",
        .ocr: "OCR 識別",
        .compress: "壓縮",
        .pdfA: "PDF/A 歸檔",
        .stamp: "浮水印與編號",
        .redact: "遮蔽",
        .tables: "擷取表格",
        .forms: "表單與簽名",
        .compare: "文件比對",
        .quality: "品質預覽",
        .privacy: "隱私模式",
        .protect: "加密",
        .unlock: "解密",
        .settings: "設定",
        .about: "關於",
        .importFiles: "匯入",
        .clear: "清除",
        .openOutput: "打開輸出",
        .documents: "文件",
        .pages: "頁",
        .encrypted: "已加密",
        .selected: "已選",
        .allFiles: "全部檔案",
        .chooseImages: "選擇圖片",
        .chooseFile: "選擇檔案",
        .sourceFile: "來源檔案",
        .targetFormat: "目標格式",
        .conversionEngine: "轉換引擎",
        .sourceToTarget: "來源格式到目標格式",
        .dependencyMissing: "缺少轉換引擎",
        .clockwise: "順時針",
        .counterclockwise: "逆時針",
        .pageRanges: "頁碼範圍",
        .password: "密碼",
        .ownerPassword: "擁有者密碼",
        .storage: "儲存",
        .localStorage: "本機",
        .iCloudAvailable: "iCloud 可用",
        .iCloudUnavailable: "iCloud 不可用",
        .system: "跟隨系統",
        .light: "淺色",
        .dark: "深色",
        .noPDF: "請先匯入 PDF。",
        .needTwoPDFs: "請選擇至少兩個 PDF。",
        .needOnePDF: "請選擇一個 PDF。",
        .needPassword: "請輸入密碼。",
        .dragFiles: "拖入 PDF 或圖片",
        .metadataReport: "元資料報告",
        .installNote: "本機測試建置",
        .chooseFolder: "選擇資料夾",
        .retryFailed: "失敗重試",
        .engineStatus: "引擎狀態",
        .watermark: "浮水印",
        .header: "頁首",
        .footer: "頁尾",
        .pageNumbers: "頁碼",
        .batesPrefix: "Bates 編號前綴",
        .redactionText: "要遮蔽的文字",
        .secondFile: "第二個檔案",
        .tableOutput: "表格輸出",
        .formReport: "欄位報告",
        .flatten: "扁平化",
        .signer: "簽名人",
        .searchablePDF: "可搜尋 PDF",
        .pdfArchive: "歸檔 PDF/A",
        .privacyMode: "本機隱私模式"
    ]
}
