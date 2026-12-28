import Foundation
import Combine

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case fr
    case en

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return T("Système", "System")
        case .fr: return "Français"
        case .en: return "English"
        }
    }
}

enum ResolvedLanguage: String {
    case fr
    case en
}

/// Interface language: French or English, chosen in settings or inherited from the system.
final class L10n: ObservableObject {
    static let shared = L10n()
    @Published var language: ResolvedLanguage = .fr

    private init() {}

    static func resolve(_ setting: AppLanguage) -> ResolvedLanguage {
        resolve(setting, preferred: Locale.preferredLanguages.first ?? "fr")
    }

    static func resolve(_ setting: AppLanguage, preferred: String) -> ResolvedLanguage {
        switch setting {
        case .fr: return .fr
        case .en: return .en
        case .system:
            return preferred.lowercased().hasPrefix("fr") ? .fr : .en
        }
    }

    func set(_ setting: AppLanguage) {
        let resolved = L10n.resolve(setting)
        if language != resolved {
            language = resolved
        }
    }

    func t(_ fr: String, _ en: String) -> String {
        language == .fr ? fr : en
    }
}

/// Translation helper: T("French text", "English text").
func T(_ fr: String, _ en: String) -> String {
    L10n.shared.t(fr, en)
}
