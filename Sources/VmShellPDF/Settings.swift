import Foundation
import AppKit
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english
    case simplifiedChinese
    case traditionalChinese

    var id: String { rawValue }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark
    case graphite
    case ocean
    case forest

    var id: String { rawValue }
}

enum StoragePreference: String, CaseIterable, Identifiable {
    case local
    case iCloud

    var id: String { rawValue }
}

struct ThemePalette {
    let accent: Color
    let sidebar: Color
    let panel: Color
    let positive: Color
    let warning: Color

    static let light = ThemePalette(
        accent: Color(red: 0.80, green: 0.08, blue: 0.10),
        sidebar: Color(red: 0.96, green: 0.96, blue: 0.95),
        panel: Color(red: 0.99, green: 0.99, blue: 0.98),
        positive: Color(red: 0.12, green: 0.52, blue: 0.31),
        warning: Color(red: 0.82, green: 0.45, blue: 0.05)
    )

    static let dark = ThemePalette(
        accent: Color(red: 0.95, green: 0.22, blue: 0.24),
        sidebar: Color(red: 0.12, green: 0.12, blue: 0.13),
        panel: Color(red: 0.17, green: 0.17, blue: 0.18),
        positive: Color(red: 0.22, green: 0.72, blue: 0.45),
        warning: Color(red: 0.95, green: 0.63, blue: 0.18)
    )

    static let graphite = ThemePalette(
        accent: Color(red: 0.38, green: 0.42, blue: 0.45),
        sidebar: Color(red: 0.91, green: 0.92, blue: 0.92),
        panel: Color(red: 0.98, green: 0.98, blue: 0.97),
        positive: Color(red: 0.16, green: 0.50, blue: 0.38),
        warning: Color(red: 0.70, green: 0.42, blue: 0.10)
    )

    static let ocean = ThemePalette(
        accent: Color(red: 0.05, green: 0.44, blue: 0.62),
        sidebar: Color(red: 0.92, green: 0.96, blue: 0.97),
        panel: Color(red: 0.98, green: 0.99, blue: 0.99),
        positive: Color(red: 0.16, green: 0.56, blue: 0.42),
        warning: Color(red: 0.82, green: 0.52, blue: 0.10)
    )

    static let forest = ThemePalette(
        accent: Color(red: 0.17, green: 0.47, blue: 0.28),
        sidebar: Color(red: 0.94, green: 0.96, blue: 0.92),
        panel: Color(red: 0.99, green: 0.99, blue: 0.97),
        positive: Color(red: 0.14, green: 0.54, blue: 0.28),
        warning: Color(red: 0.76, green: 0.48, blue: 0.12)
    )

    static let system = ThemePalette(
        accent: Color(nsColor: .controlAccentColor),
        sidebar: Color(nsColor: .controlBackgroundColor),
        panel: Color(nsColor: .windowBackgroundColor),
        positive: Color(nsColor: .systemGreen),
        warning: Color(nsColor: .systemOrange)
    )
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    @Published var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }

    @Published var storagePreference: StoragePreference {
        didSet { defaults.set(storagePreference.rawValue, forKey: Keys.storagePreference) }
    }

    private let defaults = UserDefaults.standard

    init() {
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system
        storagePreference = StoragePreference(rawValue: defaults.string(forKey: Keys.storagePreference) ?? "") ?? .local
    }

    var resolvedLanguage: AppLanguage {
        switch language {
        case .system:
            let code = Locale.current.language.languageCode?.identifier.lowercased() ?? "en"
            let region = Locale.current.language.region?.identifier.lowercased()
            if code == "zh", region == "tw" || region == "hk" || region == "mo" {
                return .traditionalChinese
            }
            if code == "zh" {
                return .simplifiedChinese
            }
            return .english
        default:
            return language
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch theme {
        case .light, .graphite, .ocean, .forest:
            return .light
        case .dark:
            return .dark
        case .system:
            return nil
        }
    }

    var palette: ThemePalette {
        switch theme {
        case .dark:
            return .dark
        case .graphite:
            return .graphite
        case .ocean:
            return .ocean
        case .forest:
            return .forest
        case .system:
            return .system
        case .light:
            return .light
        }
    }

    private enum Keys {
        static let language = "VmShellPDF.language"
        static let theme = "VmShellPDF.theme"
        static let storagePreference = "VmShellPDF.storagePreference"
    }
}
