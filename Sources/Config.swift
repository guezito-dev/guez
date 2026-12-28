import Foundation
import AppKit

// MARK: - Options

enum DisplayMode: String, Codable, CaseIterable, Identifiable {
    case remaining
    case used
    var id: String { rawValue }
    var label: String {
        switch self {
        case .remaining: return T("Reste", "Remaining")
        case .used: return T("Utilisé", "Used")
        }
    }
}

enum GoWindow: String, Codable, CaseIterable, Identifiable {
    case constrained
    case rolling
    case weekly
    case monthly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .constrained: return T("La plus contrainte", "Most constrained")
        case .rolling: return T("Fenêtre 5 h", "5 h window")
        case .weekly: return T("Semaine", "Week")
        case .monthly: return T("Mois", "Month")
        }
    }
}

enum SeparatorStyle: String, Codable, CaseIterable, Identifiable {
    case dot
    case space
    case pipe
    case slash
    var id: String { rawValue }
    var text: String {
        switch self {
        case .dot: return "  ·  "
        case .space: return "     "
        case .pipe: return "  |  "
        case .slash: return "  /  "
        }
    }
    var label: String {
        switch self {
        case .dot: return T("Point médian", "Middle dot")
        case .space: return T("Espace", "Space")
        case .pipe: return T("Barre", "Pipe")
        case .slash: return T("Barre oblique", "Slash")
        }
    }
}

enum RouterPlusPlan: String, Codable, CaseIterable, Identifiable {
    case pass
    case plus
    case max
    var id: String { rawValue }
    var label: String {
        switch self {
        case .pass: return "Pass"
        case .plus: return "Pass Plus"
        case .max: return "Pass Max"
        }
    }
    var settingsLabel: String {
        switch self {
        case .pass: return T("Pass · 125 $", "Pass · $125")
        case .plus: return T("Pass Plus · 260 $", "Pass Plus · $260")
        case .max: return T("Pass Max · 1 500 $", "Pass Max · $1,500")
        }
    }
    var allowanceUSD: Double {
        switch self {
        case .pass: return 125
        case .plus: return 260
        case .max: return 1500
        }
    }
}

// MARK: - Configuration

enum CompactBarMode: String, Codable, CaseIterable, Identifiable {
    case auto
    case always
    case never

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Auto"
        case .always: return T("Toujours", "Always")
        case .never: return T("Jamais", "Never")
        }
    }

    /// Auto: compact on narrow or notched screens (14-inch Mac), full on larger screens.
    func resolved(for screen: NSScreen?) -> Bool {
        switch self {
        case .always: return true
        case .never: return false
        case .auto:
            guard let screen else { return false }
            if screen.safeAreaInsets.top > 0 { return true }
            return screen.frame.width <= 1600
        }
    }
}

struct ProviderConfig: Codable, Identifiable, Equatable {
    var id: ProviderID
    var enabled: Bool
    var badge: String
}

struct AppConfig: Codable, Equatable {
    var providers: [ProviderConfig]
    var displayMode: DisplayMode
    var separator: SeparatorStyle
    var showErrorInBar: Bool
    var filterEnabled: Bool
    var filterMaxRemaining: Int
    var warningThreshold: Int
    var criticalThreshold: Int
    var okColorHex: String
    var warningColorHex: String
    var criticalColorHex: String
    var refreshMinutes: Int
    var goWindow: GoWindow
    var routerPlusPlan: RouterPlusPlan
    var routerPlusCycleDay: Int
    /// Optional for older config.json compatibility (nil = auto).
    var compactBar: CompactBarMode?
    /// Optional for older config.json compatibility (nil = system).
    var language: AppLanguage?
    /// Optional explicit local CLI paths (nil = auto-detect).
    var openCodeCLIPath: String?
    var grokCLIPath: String?
    var antigravityCLIPath: String?
    var codexCLIPath: String?
    var copilotCLIPath: String?
    var cursorCLIPath: String?
    var ampCLIPath: String?
    var kiroCLIPath: String?
    /// Optional Claude Code OAuth token read (statusline stays the default source).
    var claudeCodeOAuthEnabled: Bool?
    /// Optional Claude Code statusline bridge installed in ~/.claude/settings.json.
    var claudeCodeStatuslineBridge: Bool?

    // guez "Neon retro" palette: electric turquoise, signal yellow, neon magenta.
    static let defaultOKColor = "#00E5C3"
    static let defaultWarningColor = "#FFD60A"
    static let defaultCriticalColor = "#FF2E88"

    static var `default`: AppConfig {
        AppConfig(
            providers: ProviderID.allCases.map {
                ProviderConfig(id: $0, enabled: $0.isEnabledByDefault, badge: $0.defaultBadge)
            },
            displayMode: .remaining,
            separator: .dot,
            showErrorInBar: true,
            filterEnabled: false,
            filterMaxRemaining: 25,
            warningThreshold: 35,
            criticalThreshold: 15,
            okColorHex: AppConfig.defaultOKColor,
            warningColorHex: AppConfig.defaultWarningColor,
            criticalColorHex: AppConfig.defaultCriticalColor,
            refreshMinutes: 5,
            goWindow: .constrained,
            routerPlusPlan: .plus,
            routerPlusCycleDay: 27,
            compactBar: .auto,
            language: .system,
            openCodeCLIPath: nil,
            grokCLIPath: nil,
            antigravityCLIPath: nil,
            codexCLIPath: nil,
            copilotCLIPath: nil,
            cursorCLIPath: nil,
            ampCLIPath: nil,
            kiroCLIPath: nil,
            claudeCodeOAuthEnabled: false,
            claudeCodeStatuslineBridge: false
        )
    }

    var resolvedCompactBar: CompactBarMode { compactBar ?? .auto }
    var resolvedLanguage: AppLanguage { language ?? .system }
    var resolvedClaudeCodeOAuth: Bool { claudeCodeOAuthEnabled ?? false }
    var resolvedClaudeCodeStatuslineBridge: Bool { claudeCodeStatuslineBridge ?? false }

    func normalized() -> AppConfig {
        var copy = self
        // Providers: keep existing order, append missing providers.
        var seen = Set<ProviderID>()
        var cleaned: [ProviderConfig] = []
        for provider in copy.providers where !seen.contains(provider.id) {
            seen.insert(provider.id)
            var p = provider
            if p.badge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                p.badge = p.id.defaultBadge
            } else {
                p.badge = String(p.badge.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4))
            }
            cleaned.append(p)
        }
        for id in ProviderID.allCases where !seen.contains(id) {
            cleaned.append(ProviderConfig(id: id, enabled: id.isEnabledByDefault, badge: id.defaultBadge))
        }
        copy.providers = cleaned

        copy.warningThreshold = min(100, max(5, copy.warningThreshold))
        copy.criticalThreshold = min(copy.warningThreshold - 1, max(0, copy.criticalThreshold))
        copy.filterMaxRemaining = min(95, max(5, copy.filterMaxRemaining))
        copy.refreshMinutes = min(30, max(1, copy.refreshMinutes))
        copy.routerPlusCycleDay = min(28, max(1, copy.routerPlusCycleDay))
        copy.compactBar = copy.compactBar ?? .auto
        copy.language = copy.language ?? .system
        copy.openCodeCLIPath = AppConfig.cleanPath(copy.openCodeCLIPath)
        copy.grokCLIPath = AppConfig.cleanPath(copy.grokCLIPath)
        copy.antigravityCLIPath = AppConfig.cleanPath(copy.antigravityCLIPath)
        copy.codexCLIPath = AppConfig.cleanPath(copy.codexCLIPath)
        copy.copilotCLIPath = AppConfig.cleanPath(copy.copilotCLIPath)
        copy.cursorCLIPath = AppConfig.cleanPath(copy.cursorCLIPath)
        copy.ampCLIPath = AppConfig.cleanPath(copy.ampCLIPath)
        copy.kiroCLIPath = AppConfig.cleanPath(copy.kiroCLIPath)
        copy.claudeCodeOAuthEnabled = copy.claudeCodeOAuthEnabled ?? false
        copy.claudeCodeStatuslineBridge = copy.claudeCodeStatuslineBridge ?? false
        copy.okColorHex = AppConfig.validHex(copy.okColorHex, fallback: AppConfig.defaultOKColor)
        copy.warningColorHex = AppConfig.validHex(copy.warningColorHex, fallback: AppConfig.defaultWarningColor)
        copy.criticalColorHex = AppConfig.validHex(copy.criticalColorHex, fallback: AppConfig.defaultCriticalColor)
        // Soft migration: old default palettes are replaced by the
        // guez "Neon retro" palette.
        if ["#2EB85C", "#5ECF8E", "#8FAFC4"].contains(copy.okColorHex) { copy.okColorHex = AppConfig.defaultOKColor }
        if ["#F5A623", "#E8B04A", "#D4A373"].contains(copy.warningColorHex) { copy.warningColorHex = AppConfig.defaultWarningColor }
        if ["#F05252", "#F07167", "#E2664B"].contains(copy.criticalColorHex) { copy.criticalColorHex = AppConfig.defaultCriticalColor }
        return copy
    }

    static func cleanPath(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func validHex(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let hex = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) else { return fallback }
        return "#" + hex.uppercased()
    }

    func badge(for id: ProviderID) -> String {
        guard let provider = providers.first(where: { $0.id == id }) else { return id.defaultBadge }
        return BarBuilder.sanitizedBadge(provider.badge, fallback: id.defaultBadge)
    }
}

// MARK: - Paths and storage

enum AppPaths {
    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(AppIdentity.supportDirectoryName, isDirectory: true)
    }()

    static var configURL: URL { supportDirectory.appendingPathComponent("config.json") }
    static var credentialsURL: URL { supportDirectory.appendingPathComponent("credentials.json") }
    static var secretSettingsURL: URL { supportDirectory.appendingPathComponent("secret-settings.json") }
    static var cacheURL: URL { supportDirectory.appendingPathComponent("snapshot.json") }

    static func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    static func ensureSupportDirectory() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: supportDirectory.path) {
            try fm.createDirectory(at: supportDirectory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        } else {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: supportDirectory.path)
        }
        excludeFromBackup(supportDirectory)
    }

    static func writePrivateFile(_ data: Data, to url: URL, permissions: Int = 0o600) throws {
        try ensureSupportDirectory()
        try data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        excludeFromBackup(url)
    }

    /// Overwrites a sensitive file before deleting it: zeroes its content, syncs,
    /// then removes it. Best effort on copy-on-write file systems.
    static func secureRemove(at url: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            let size = (try? handle.seekToEnd()) ?? 0
            if size > 0 {
                let zeros = Data(count: Int(min(size, 1_048_576)))
                var remaining = Int(size)
                while remaining > 0 {
                    let chunk = min(remaining, zeros.count)
                    handle.write(zeros.prefix(chunk))
                    remaining -= chunk
                }
                try? handle.synchronize()
            }
            try? handle.close()
        }
        try? fm.removeItem(at: url)
    }

    static func loadSecretSettings(from url: URL = AppPaths.secretSettingsURL) -> SecretSettings {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SecretSettings.self, from: data) else {
            return SecretSettings()
        }
        return decoded
    }

    static func loadConfig() -> AppConfig {
        guard let data = try? Data(contentsOf: configURL),
              let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig.default
        }
        return decoded.normalized()
    }

    static func saveConfig(_ config: AppConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? writePrivateFile(data, to: configURL, permissions: 0o600)
    }

    static func loadCache() -> [ProviderID: ProviderReading] {
        guard let data = try? Data(contentsOf: cacheURL) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let raw = try? decoder.decode([String: ProviderReading].self, from: data) else { return [:] }
        var result: [ProviderID: ProviderReading] = [:]
        for (key, value) in raw {
            if let id = ProviderID(rawValue: key), value.provider == id {
                result[id] = value.clearedError()
            }
        }
        return result
    }

    static func saveCache(_ readings: [ProviderID: ProviderReading]) {
        var cleaned: [String: ProviderReading] = [:]
        for (id, reading) in readings where reading.hasData {
            cleaned[id.rawValue] = reading.clearedError()
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(cleaned) else { return }
        try? writePrivateFile(data, to: cacheURL, permissions: 0o600)
    }
}
