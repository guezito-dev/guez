import Foundation

// MARK: - Providers

enum ProviderID: String, Codable, CaseIterable, Identifiable {
    // Original providers
    case openCodeGo = "opencode-go"
    case routerPlus = "routerplus"
    case openRouter = "openrouter"
    case grokUltra = "grok-ultra"
    // Quota-based plans
    case zai = "zai"
    case minimax = "minimax"
    case synthetic = "synthetic"
    case elevenLabs = "elevenlabs"
    // Account balances
    case deepSeek = "deepseek"
    case moonshot = "moonshot"
    case stability = "stability"
    case deepgram = "deepgram"
    // API spend (admin / organization keys)
    case anthropic = "anthropic"
    case openAI = "openai"
    case cursor = "cursor"
    case githubCopilot = "github-copilot"
    case together = "together"
    case fireworks = "fireworks"
    case vercel = "vercel"
    // CLI and OAuth plans (second wave)
    case claudeCode = "claude-code"
    case codex = "codex"
    case gemini = "gemini"
    case antigravity = "antigravity"
    case copilotCLI = "copilot-cli"
    case cursorCLI = "cursor-cli"
    case amp = "amp"
    case kiro = "kiro"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openCodeGo: return "OpenCode Go"
        case .routerPlus: return "RouterPlus Pass"
        case .openRouter: return "OpenRouter"
        case .grokUltra: return "Grok Ultra"
        case .zai: return "Z.ai GLM"
        case .minimax: return "MiniMax"
        case .synthetic: return "Synthetic"
        case .elevenLabs: return "ElevenLabs"
        case .deepSeek: return "DeepSeek"
        case .moonshot: return "Moonshot Kimi"
        case .stability: return "Stability AI"
        case .deepgram: return "Deepgram"
        case .anthropic: return "Anthropic Claude"
        case .openAI: return "OpenAI"
        case .cursor: return "Cursor"
        case .githubCopilot: return "GitHub Copilot"
        case .together: return "Together AI"
        case .fireworks: return "Fireworks AI"
        case .vercel: return "Vercel"
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        case .antigravity: return "Antigravity"
        case .copilotCLI: return "Copilot CLI"
        case .cursorCLI: return "Cursor CLI"
        case .amp: return "Amp"
        case .kiro: return "Kiro"
        }
    }

    /// Short name for the hover panel.
    var shortName: String {
        switch self {
        case .openCodeGo: return "OpenCode Go"
        case .routerPlus: return "RouterPlus"
        case .openRouter: return "OpenRouter"
        case .grokUltra: return "Grok Ultra"
        case .zai: return "GLM"
        case .minimax: return "MiniMax"
        case .synthetic: return "Synthetic"
        case .elevenLabs: return "ElevenLabs"
        case .deepSeek: return "DeepSeek"
        case .moonshot: return "Kimi"
        case .stability: return "Stability"
        case .deepgram: return "Deepgram"
        case .anthropic: return "Claude"
        case .openAI: return "OpenAI"
        case .cursor: return "Cursor"
        case .githubCopilot: return "Copilot"
        case .together: return "Together"
        case .fireworks: return "Fireworks"
        case .vercel: return "Vercel"
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        case .antigravity: return "Antigravity"
        case .copilotCLI: return "Copilot"
        case .cursorCLI: return "Cursor CLI"
        case .amp: return "Amp"
        case .kiro: return "Kiro"
        }
    }

    var defaultBadge: String {
        switch self {
        case .openCodeGo: return "GO"
        case .routerPlus: return "RP"
        case .openRouter: return "OR"
        case .grokUltra: return "GK"
        case .zai: return "GLM"
        case .minimax: return "MM"
        case .synthetic: return "SY"
        case .elevenLabs: return "EL"
        case .deepSeek: return "DS"
        case .moonshot: return "KM"
        case .stability: return "ST"
        case .deepgram: return "DG"
        case .anthropic: return "CL"
        case .openAI: return "OA"
        case .cursor: return "CU"
        case .githubCopilot: return "GH"
        case .together: return "TG"
        case .fireworks: return "FW"
        case .vercel: return "VC"
        case .claudeCode: return "CC"
        case .codex: return "CX"
        case .gemini: return "GM"
        case .antigravity: return "AG"
        case .copilotCLI: return "CP"
        case .cursorCLI: return "CR"
        case .amp: return "AM"
        case .kiro: return "KR"
        }
    }

    var shortDescription: String {
        switch self {
        case .openCodeGo: return T("5 h · semaine · mois", "5 h · week · month")
        case .routerPlus: return T("Pass DeepSeek mensuel", "Monthly DeepSeek Pass")
        case .openRouter: return T("Utilisation du crédit du compte", "Account credit usage")
        case .grokUltra: return T("Pool hebdomadaire Ultra", "Weekly Ultra pool")
        case .zai: return T("5 h · semaine", "5 h · week")
        case .minimax: return T("5 h · semaine", "5 h · week")
        case .synthetic: return T("Semaine · 5 h", "Week · 5 h")
        case .elevenLabs: return T("Crédits caractères", "Character credits")
        case .deepSeek: return T("Solde du compte", "Account balance")
        case .moonshot: return T("Solde du compte", "Account balance")
        case .stability: return T("Crédits du compte", "Account credits")
        case .deepgram: return T("Solde du projet", "Project balance")
        case .anthropic: return T("Dépense mensuelle (clé admin)", "Monthly spend (admin key)")
        case .openAI: return T("Dépense mensuelle (clé admin)", "Monthly spend (admin key)")
        case .cursor: return T("Dépense équipe du mois", "Team spend this month")
        case .githubCopilot: return T("Crédits IA du mois", "AI credits this month")
        case .together: return T("Dépense organisation du mois", "Org spend this month")
        case .fireworks: return T("Dépense compte du mois", "Account spend this month")
        case .vercel: return T("Dépense équipe du mois", "Team spend this month")
        case .claudeCode: return T("5 h · semaine (statusline ou OAuth)", "5 h · week (statusline or OAuth)")
        case .codex: return T("5 h · semaine (CLI ou OAuth)", "5 h · week (CLI or OAuth)")
        case .gemini: return T("Quota CLI Gemini (OAuth)", "Gemini CLI quota (OAuth)")
        case .antigravity: return T("Quota agy (Gemini, Claude, GPT)", "agy quota (Gemini, Claude, GPT)")
        case .copilotCLI: return T("Quota Copilot CLI", "Copilot CLI quota")
        case .cursorCLI: return T("Limite mensuelle Cursor CLI", "Cursor CLI monthly limit")
        case .amp: return T("Crédits Amp", "Amp credits")
        case .kiro: return T("Crédits mensuels Kiro", "Kiro monthly credits")
        }
    }

    var accentHex: String {
        switch self {
        case .openCodeGo: return "#0EA5A4"
        case .routerPlus: return "#6366F1"
        case .openRouter: return "#64748B"
        case .grokUltra: return "#F97316"
        case .zai: return "#3B82F6"
        case .minimax: return "#E11D48"
        case .synthetic: return "#A855F7"
        case .elevenLabs: return "#F59E0B"
        case .deepSeek: return "#4D6BFE"
        case .moonshot: return "#8B5CF6"
        case .stability: return "#7C3AED"
        case .deepgram: return "#13EF93"
        case .anthropic: return "#D97757"
        case .openAI: return "#10A37F"
        case .cursor: return "#9CA3AF"
        case .githubCopilot: return "#6E40C9"
        case .together: return "#F43F5E"
        case .fireworks: return "#FB923C"
        case .vercel: return "#A1A1AA"
        case .claudeCode: return "#D97757"
        case .codex: return "#10A37F"
        case .gemini: return "#4285F4"
        case .antigravity: return "#8B5CF6"
        case .copilotCLI: return "#6E40C9"
        case .cursorCLI: return "#9CA3AF"
        case .amp: return "#F97316"
        case .kiro: return "#7C3AED"
        }
    }
}

enum HealthLevel: String, Codable, Equatable {
    case ok
    case warning
    case critical
    case unknown
}

// MARK: - Readings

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
    /// Compact value shown in the popover for balance or spend providers.
    var primaryValue: String? = nil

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

    func clearedError() -> ProviderReading {
        var copy = self
        copy.error = nil
        return copy
    }
}

// MARK: - Menu bar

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
}

// MARK: - Health level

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

// MARK: - Bar builder

enum BarBuilder {
    static func sanitizedBadge(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        return String(trimmed.prefix(4))
    }

    static func segments(config: AppConfig, readings: [ProviderID: ProviderReading]) -> [BarSegment] {
        let enabled = config.providers.filter { $0.enabled }
        if enabled.isEmpty {
            return [BarSegment(provider: nil, text: T("Fournisseurs", "Providers"), level: .unknown)]
        }
        if readings.isEmpty {
            return [BarSegment(provider: nil, text: "…", level: .unknown)]
        }

        var result: [BarSegment] = []
        var knownCount = 0
        var errorCount = 0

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

            if let value = reading.primaryValue, !value.isEmpty {
                let level: HealthLevel = reading.limited ? .critical : .ok
                result.append(BarSegment(provider: provider.id, text: value, level: level))
                continue
            }

            guard let remaining = reading.remainingPercent else {
                if !config.filterEnabled {
                    result.append(BarSegment(provider: provider.id, text: "--", level: .unknown))
                }
                continue
            }

            if config.filterEnabled && remaining > Double(config.filterMaxRemaining) {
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
            return [BarSegment(provider: nil, text: T("Fournisseurs", "Providers"), level: .unknown)]
        }

        return result
    }

    /// Diagnostic text: "GO 0%  ·  RP 96%".
    static func plainText(_ segments: [BarSegment], separator: SeparatorStyle) -> String {
        segments.map { segment in
            if let provider = segment.provider {
                return "\(provider.defaultBadge) \(segment.text)"
            }
            return segment.text
        }.joined(separator: separator.text)
    }

    /// Bar tooltip: one line per displayed plan, readable at a glance.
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
                if let value = reading.primaryValue, !value.isEmpty {
                    lines.append("\(name) : \(value) \(reading.primaryLabel)")
                } else {
                    lines.append(T("\(name) : sans plafond", "\(name): no limit"))
                }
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
            guard let reading = readings[provider.id], reading.hasData else {
                parts.append(T("\(name) : donnée indisponible", "\(name): data unavailable"))
                continue
            }
            guard let remaining = reading.remainingPercent else {
                if let value = reading.primaryValue, !value.isEmpty {
                    parts.append("\(name) : \(value) \(reading.primaryLabel)")
                } else {
                    parts.append(T("\(name) : sans plafond", "\(name): no limit"))
                }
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
