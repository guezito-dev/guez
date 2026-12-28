import Foundation

// MARK: - Fournisseurs

enum ProviderID: String, Codable, CaseIterable, Identifiable {
    case openCodeGo = "opencode-go"
    case routerPlus = "routerplus"
    case openRouter = "openrouter"
    case grokUltra = "grok-ultra"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openCodeGo: return "OpenCode Go"
        case .routerPlus: return "RouterPlus Pass"
        case .openRouter: return "OpenRouter"
        case .grokUltra: return "Grok Ultra"
        }
    }

    /// Nom court pour l'infobulle de survol.
    var shortName: String {
        switch self {
        case .openCodeGo: return "OpenCode Go"
        case .routerPlus: return "RouterPlus"
        case .openRouter: return "OpenRouter"
        case .grokUltra: return "Grok Ultra"
        }
    }

    var defaultBadge: String {
        switch self {
        case .openCodeGo: return "GO"
        case .routerPlus: return "RP"
        case .openRouter: return "OR"
        case .grokUltra: return "GK"
        }
    }

    var shortDescription: String {
        switch self {
        case .openCodeGo: return T("5 h · semaine · mois", "5 h · week · month")
        case .routerPlus: return T("Pass DeepSeek mensuel", "Monthly DeepSeek Pass")
        case .openRouter: return T("Plafonds de clé ou workspace", "Key or workspace limits")
        case .grokUltra: return T("Pool hebdomadaire Ultra", "Weekly Ultra pool")
        }
    }

    var accentHex: String {
        switch self {
        case .openCodeGo: return "#0EA5A4"
        case .routerPlus: return "#6366F1"
        case .openRouter: return "#64748B"
        case .grokUltra: return "#F97316"
        }
    }
}

enum HealthLevel: String, Codable, Equatable {
    case ok
    case warning
    case critical
    case unknown
}

// MARK: - Mesures

struct Meter: Codable, Identifiable, Equatable {
    var id: String
    var label: String
    var usedPercent: Double
    var remainingPercent: Double
    var resetsAt: Date?
    var limited: Bool
    var detail: String?
}

struct ProviderReading: Codable, Equatable {
    var provider: ProviderID
    var updatedAt: Date?
    var plan: String?
    var primaryLabel: String
    var usedPercent: Double?
    var remainingPercent: Double?
    var limited: Bool
    var headline: String?
    var meters: [Meter]
    var notes: [String]
    var error: String?

    static func failed(_ provider: ProviderID, error: String) -> ProviderReading {
        ProviderReading(
            provider: provider,
            updatedAt: nil,
            plan: nil,
            primaryLabel: "",
            usedPercent: nil,
            remainingPercent: nil,
            limited: false,
            headline: nil,
            meters: [],
            notes: [],
            error: error
        )
    }

    var hasData: Bool { updatedAt != nil }

    func withError(_ message: String) -> ProviderReading {
        var copy = self
        copy.error = message
        return copy
    }

    func clearedError() -> ProviderReading {
        var copy = self
        copy.error = nil
        return copy
    }
}

// MARK: - Barre des menus

struct BarSegment: Equatable {
    var provider: ProviderID?
    var text: String
    var level: HealthLevel
}

struct MenuBarSnapshot: Equatable {
    var segments: [BarSegment]
    var separator: SeparatorStyle
    var okColorHex: String
    var warningColorHex: String
    var criticalColorHex: String
    var accessibilityLabel: String
    var tooltip: String

    func colorHex(for level: HealthLevel) -> String {
        switch level {
        case .ok: return okColorHex
        case .warning: return warningColorHex
        case .critical: return criticalColorHex
        case .unknown: return "#8E8E88"
        }
    }

    func color(for level: HealthLevel) -> String { colorHex(for: level) }
}

// MARK: - Niveau de santé

enum HealthRules {
    static func level(remainingPercent: Double?, limited: Bool, config: AppConfig) -> HealthLevel {
        if limited { return .critical }
        guard let remaining = remainingPercent else { return .unknown }
        if remaining <= Double(config.criticalThreshold) { return .critical }
        if remaining <= Double(config.warningThreshold) { return .warning }
        return .ok
    }

    static func level(for reading: ProviderReading, config: AppConfig) -> HealthLevel {
        guard reading.updatedAt != nil else { return .unknown }
        return level(remainingPercent: reading.remainingPercent, limited: reading.limited, config: config)
    }
}

// MARK: - Construction de la barre

enum BarBuilder {
    static func sanitizedBadge(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        return String(trimmed.prefix(4))
    }

    static func segments(config: AppConfig, readings: [ProviderID: ProviderReading]) -> [BarSegment] {
        let enabled = config.providers.filter { $0.enabled }
        if enabled.isEmpty {
            return [BarSegment(provider: nil, text: T("Forfaits", "Plans"), level: .unknown)]
        }
        if readings.isEmpty {
            return [BarSegment(provider: nil, text: "…", level: .unknown)]
        }

        var result: [BarSegment] = []
        var knownCount = 0
        var errorCount = 0
        var hiddenByFilter = 0

        for provider in enabled {
            guard let reading = readings[provider.id] else {
                errorCount += 1
                if config.showErrorInBar {
                    result.append(BarSegment(provider: provider.id, text: "?", level: .unknown))
                }
                continue
            }

            guard reading.hasData else {
                errorCount += 1
                if config.showErrorInBar {
                    result.append(BarSegment(provider: provider.id, text: "?", level: .unknown))
                }
                continue
            }

            knownCount += 1

            guard let remaining = reading.remainingPercent else {
                if config.filterEnabled {
                    hiddenByFilter += 1
                } else {
                    result.append(BarSegment(provider: provider.id, text: "--", level: .unknown))
                }
                continue
            }

            if config.filterEnabled && remaining > Double(config.filterMaxRemaining) {
                hiddenByFilter += 1
                continue
            }

            let level = HealthRules.level(remainingPercent: remaining, limited: reading.limited, config: config)
            let used = reading.usedPercent ?? max(0, min(100, 100 - remaining))
            let shown = config.displayMode == .remaining ? remaining : used
            result.append(BarSegment(provider: provider.id, text: Formatting.barPercent(shown), level: level))
        }

        if result.isEmpty {
            if config.filterEnabled && knownCount > 0 {
                return [BarSegment(provider: nil, text: T("Tout OK", "All OK"), level: .ok)]
            }
            if config.filterEnabled && errorCount > 0 {
                return [BarSegment(provider: nil, text: "?", level: .unknown)]
            }
            if knownCount == 0 && errorCount == 0 {
                return [BarSegment(provider: nil, text: "…", level: .unknown)]
            }
            return [BarSegment(provider: nil, text: T("Forfaits", "Plans"), level: .unknown)]
        }

        _ = hiddenByFilter
        return result
    }

    /// Texte de diagnostic : « GO 0%  ·  RP 96% ».
    static func plainText(_ segments: [BarSegment], separator: SeparatorStyle) -> String {
        segments.map { segment in
            if let provider = segment.provider {
                return "\(provider.defaultBadge) \(segment.text)"
            }
            return segment.text
        }.joined(separator: separator.text)
    }

    /// Infobulle de la barre : une ligne par forfait affiché, lisible d'un coup d'œil.
    static func tooltip(config: AppConfig, readings: [ProviderID: ProviderReading], segments: [BarSegment], updatedAt: Date? = nil) -> String {
        var lines: [String] = []
        if let updatedAt {
            lines.append("guez · \(Formatting.timeOnly(updatedAt))")
        } else {
            lines.append("guez")
        }
        if segments.isEmpty {
            return lines.joined(separator: "\n")
        }
        if segments.count == 1 && (segments[0].text == "Tout OK" || segments[0].text == "All OK") {
            lines.append(T("Tout est au-dessus du seuil", "Everything is above threshold"))
            return lines.joined(separator: "\n")
        }
        for segment in segments {
            guard let id = segment.provider else { continue }
            let name = id.displayName
            guard let reading = readings[id], reading.hasData else {
                lines.append(T("\(name) : indisponible", "\(name): unavailable"))
                continue
            }
            guard let remaining = reading.remainingPercent else {
                lines.append(T("\(name) : sans plafond", "\(name): no limit"))
                continue
            }
            let used = reading.usedPercent ?? max(0, min(100, 100 - remaining))
            let value = config.displayMode == .remaining ? remaining : used
            let suffix = config.displayMode == .remaining ? T("restant", "remaining") : T("utilisé", "used")
            var line = T("\(name) : \(Formatting.intPercent(value)) \(suffix)", "\(name): \(Formatting.intPercent(value)) \(suffix)")
            if reading.limited { line += T(" · limité", " · limited") }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    static func accessibilityLabel(config: AppConfig, readings: [ProviderID: ProviderReading], segments: [BarSegment]) -> String {
        if segments.isEmpty { return "guez" }
        if segments.count == 1 && (segments[0].text == "Tout OK" || segments[0].text == "All OK") {
            return T("guez : tout est au-dessus du seuil", "guez: everything is above threshold")
        }
        var parts: [String] = []
        for provider in config.providers where provider.enabled {
            let name = provider.id.displayName
            guard let reading = readings[provider.id], reading.hasData, let remaining = reading.remainingPercent else {
                parts.append(T("\(name) : donnée indisponible", "\(name): data unavailable"))
                continue
            }
            if config.filterEnabled && remaining > Double(config.filterMaxRemaining) { continue }
            let used = reading.usedPercent ?? max(0, min(100, 100 - remaining))
            let value = config.displayMode == .remaining ? remaining : used
            let suffix = config.displayMode == .remaining ? T("restant", "remaining") : T("utilisé", "used")
            parts.append(T("\(name) : \(Formatting.intPercent(value)) \(suffix)", "\(name): \(Formatting.intPercent(value)) \(suffix)"))
        }
        if parts.isEmpty { parts.append(T("tout est au-dessus du seuil", "everything is above threshold")) }
        return T("guez : ", "guez: ") + parts.joined(separator: ", ")
    }
}
