import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Codable {
    case system
    case zhHans = "zh-Hans"
    case en

    var isChinese: Bool {
        switch self {
        case .zhHans:
            return true
        case .en:
            return false
        case .system:
            return Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true
        }
    }

    var pickerLabel: String {
        switch self {
        case .system: return L10n.t("Follow System", "跟随系统")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "appLanguage")
        }
    }

    var isChinese: Bool { language.isChinese }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: "appLanguage"),
           let saved = AppLanguage(rawValue: raw) {
            language = saved
        } else {
            language = .system
        }
    }
}

enum L10n {
    static func t(_ en: String, _ zh: String) -> String {
        LanguageManager.shared.isChinese ? zh : en
    }
}
