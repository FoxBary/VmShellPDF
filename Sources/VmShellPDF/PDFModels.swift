import Foundation

struct PDFFile: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let pageCount: Int
    let isEncrypted: Bool

    var name: String {
        url.deletingPathExtension().lastPathComponent
    }

    var fileName: String {
        url.lastPathComponent
    }
}

enum PDFTool: String, CaseIterable, Identifiable {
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

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .library: return "tray.full"
        case .convert: return "arrow.left.arrow.right"
        case .merge: return "doc.on.doc"
        case .split: return "scissors"
        case .rotate: return "rotate.right"
        case .extract: return "rectangle.stack.badge.minus"
        case .imageToPDF: return "photo.on.rectangle.angled"
        case .pdfToImage: return "photo"
        case .batch: return "folder.badge.gearshape"
        case .ocr: return "text.viewfinder"
        case .compress: return "arrow.down.forward.and.arrow.up.backward"
        case .pdfA: return "archivebox"
        case .stamp: return "number.square"
        case .redact: return "rectangle.fill.on.rectangle.fill"
        case .tables: return "tablecells"
        case .forms: return "signature"
        case .compare: return "doc.text.magnifyingglass"
        case .quality: return "checklist"
        case .privacy: return "hand.raised"
        case .protect: return "lock"
        case .unlock: return "lock.open"
        case .metadata: return "info.circle"
        case .settings: return "gearshape"
        case .about: return "building.2"
        }
    }

    var titleKey: L10nKey {
        switch self {
        case .library: return .library
        case .convert: return .convert
        case .merge: return .merge
        case .split: return .split
        case .rotate: return .rotate
        case .extract: return .extract
        case .imageToPDF: return .imageToPDF
        case .pdfToImage: return .pdfToImage
        case .batch: return .batch
        case .ocr: return .ocr
        case .compress: return .compress
        case .pdfA: return .pdfA
        case .stamp: return .stamp
        case .redact: return .redact
        case .tables: return .tables
        case .forms: return .forms
        case .compare: return .compare
        case .quality: return .quality
        case .privacy: return .privacy
        case .protect: return .protect
        case .unlock: return .unlock
        case .metadata: return .metadata
        case .settings: return .settings
        case .about: return .about
        }
    }
}

enum OperationMessage: Equatable {
    case idle
    case success(String)
    case failure(String)
}

extension OperationMessage {
    var text: String {
        switch self {
        case .idle: return ""
        case .success(let text), .failure(let text): return text
        }
    }
}
