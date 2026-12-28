import Foundation
import Security

// MARK: - Secret model

struct Credentials: Codable, Equatable {
    var routerPlusInferenceKey: String = ""
    var routerPlusManagementKey: String = ""
    var openRouterKey: String = ""
    /// Keys for the additional providers, keyed by SecretKey.rawValue.
    var extra: [String: String] = [:]

    init(routerPlusInferenceKey: String = "",
         routerPlusManagementKey: String = "",
         openRouterKey: String = "",
         extra: [String: String] = [:]) {
        self.routerPlusInferenceKey = routerPlusInferenceKey
        self.routerPlusManagementKey = routerPlusManagementKey
        self.openRouterKey = openRouterKey
        self.extra = extra
    }

    enum CodingKeys: String, CodingKey {
        case routerPlusInferenceKey, routerPlusManagementKey, openRouterKey, extra
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routerPlusInferenceKey = try container.decodeIfPresent(String.self, forKey: .routerPlusInferenceKey) ?? ""
        routerPlusManagementKey = try container.decodeIfPresent(String.self, forKey: .routerPlusManagementKey) ?? ""
        openRouterKey = try container.decodeIfPresent(String.self, forKey: .openRouterKey) ?? ""
        extra = try container.decodeIfPresent([String: String].self, forKey: .extra) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(routerPlusInferenceKey, forKey: .routerPlusInferenceKey)
        try container.encode(routerPlusManagementKey, forKey: .routerPlusManagementKey)
        try container.encode(openRouterKey, forKey: .openRouterKey)
        if !extra.isEmpty {
            try container.encode(extra, forKey: .extra)
        }
    }

    func value(for key: SecretKey) -> String {
        switch key {
        case .routerPlusInference: return routerPlusInferenceKey
        case .routerPlusManagement: return routerPlusManagementKey
        case .openRouter: return openRouterKey
        default: return extra[key.rawValue] ?? ""
        }
    }

    mutating func set(_ value: String, for key: SecretKey) {
        switch key {
        case .routerPlusInference: routerPlusInferenceKey = value
        case .routerPlusManagement: routerPlusManagementKey = value
        case .openRouter: openRouterKey = value
        default:
            if value.isEmpty {
                extra.removeValue(forKey: key.rawValue)
            } else {
                extra[key.rawValue] = value
            }
        }
    }

    func trimmed() -> Credentials {
        var copy = self
        copy.routerPlusInferenceKey = routerPlusInferenceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.routerPlusManagementKey = routerPlusManagementKey.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.openRouterKey = openRouterKey.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.extra = extra.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = trimmed }
        }
        return copy
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInferenceKey.isEmpty
            && clean.routerPlusManagementKey.isEmpty
            && clean.openRouterKey.isEmpty
            && clean.extra.isEmpty
    }
}

enum SecretStorageMode: String, Codable, CaseIterable, Identifiable {
    case keychain
    case environment
    case command

    var id: String { rawValue }

    var label: String {
        switch self {
        case .keychain: return T("Trousseau macOS", "macOS Keychain")
        case .environment: return T("Variables d'environnement", "Environment variables")
        case .command: return T("Commande externe", "External command")
        }
    }
}

struct SecretCommands: Codable, Equatable {
    var routerPlusInference: String = ""
    var routerPlusManagement: String = ""
    var openRouter: String = ""
    var extra: [String: String] = [:]

    init(routerPlusInference: String = "",
         routerPlusManagement: String = "",
         openRouter: String = "",
         extra: [String: String] = [:]) {
        self.routerPlusInference = routerPlusInference
        self.routerPlusManagement = routerPlusManagement
        self.openRouter = openRouter
        self.extra = extra
    }

    enum CodingKeys: String, CodingKey {
        case routerPlusInference, routerPlusManagement, openRouter, extra
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routerPlusInference = try container.decodeIfPresent(String.self, forKey: .routerPlusInference) ?? ""
        routerPlusManagement = try container.decodeIfPresent(String.self, forKey: .routerPlusManagement) ?? ""
        openRouter = try container.decodeIfPresent(String.self, forKey: .openRouter) ?? ""
        extra = try container.decodeIfPresent([String: String].self, forKey: .extra) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(routerPlusInference, forKey: .routerPlusInference)
        try container.encode(routerPlusManagement, forKey: .routerPlusManagement)
        try container.encode(openRouter, forKey: .openRouter)
        if !extra.isEmpty {
            try container.encode(extra, forKey: .extra)
        }
    }

    func value(for key: SecretKey) -> String {
        switch key {
        case .routerPlusInference: return routerPlusInference
        case .routerPlusManagement: return routerPlusManagement
        case .openRouter: return openRouter
        default: return extra[key.rawValue] ?? ""
        }
    }

    mutating func set(_ value: String, for key: SecretKey) {
        switch key {
        case .routerPlusInference: routerPlusInference = value
        case .routerPlusManagement: routerPlusManagement = value
        case .openRouter: openRouter = value
        default:
            if value.isEmpty {
                extra.removeValue(forKey: key.rawValue)
            } else {
                extra[key.rawValue] = value
            }
        }
    }

    func trimmed() -> SecretCommands {
        var copy = self
        copy.routerPlusInference = routerPlusInference.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.routerPlusManagement = routerPlusManagement.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.openRouter = openRouter.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.extra = extra.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = trimmed }
        }
        return copy
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInference.isEmpty
            && clean.routerPlusManagement.isEmpty
            && clean.openRouter.isEmpty
            && clean.extra.isEmpty
    }
}

struct SecretEnvironment: Codable, Equatable {
    var routerPlusInference: String = "ROUTERPLUS_INFERENCE_KEY"
    var routerPlusManagement: String = "ROUTERPLUS_MANAGEMENT_KEY"
    var openRouter: String = "OPENROUTER_API_KEY"
    var extra: [String: String] = [:]

    init(routerPlusInference: String = "ROUTERPLUS_INFERENCE_KEY",
         routerPlusManagement: String = "ROUTERPLUS_MANAGEMENT_KEY",
         openRouter: String = "OPENROUTER_API_KEY",
         extra: [String: String] = [:]) {
        self.routerPlusInference = routerPlusInference
        self.routerPlusManagement = routerPlusManagement
        self.openRouter = openRouter
        self.extra = extra
    }

    enum CodingKeys: String, CodingKey {
        case routerPlusInference, routerPlusManagement, openRouter, extra
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        routerPlusInference = try container.decodeIfPresent(String.self, forKey: .routerPlusInference) ?? "ROUTERPLUS_INFERENCE_KEY"
        routerPlusManagement = try container.decodeIfPresent(String.self, forKey: .routerPlusManagement) ?? "ROUTERPLUS_MANAGEMENT_KEY"
        openRouter = try container.decodeIfPresent(String.self, forKey: .openRouter) ?? "OPENROUTER_API_KEY"
        extra = try container.decodeIfPresent([String: String].self, forKey: .extra) ?? [:]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(routerPlusInference, forKey: .routerPlusInference)
        try container.encode(routerPlusManagement, forKey: .routerPlusManagement)
        try container.encode(openRouter, forKey: .openRouter)
        if !extra.isEmpty {
            try container.encode(extra, forKey: .extra)
        }
    }

    func name(for key: SecretKey) -> String {
        switch key {
        case .routerPlusInference: return routerPlusInference
        case .routerPlusManagement: return routerPlusManagement
        case .openRouter: return openRouter
        default: return extra[key.rawValue] ?? key.defaultEnvironmentName
        }
    }

    mutating func setName(_ value: String, for key: SecretKey) {
        switch key {
        case .routerPlusInference: routerPlusInference = value
        case .routerPlusManagement: routerPlusManagement = value
        case .openRouter: openRouter = value
        default: extra[key.rawValue] = value
        }
    }

    func trimmed() -> SecretEnvironment {
        var copy = self
        copy.routerPlusInference = routerPlusInference.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.routerPlusManagement = routerPlusManagement.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.openRouter = openRouter.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.extra = extra.reduce(into: [:]) { result, pair in
            let trimmed = pair.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[pair.key] = trimmed }
        }
        return copy
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInference.isEmpty
            && clean.routerPlusManagement.isEmpty
            && clean.openRouter.isEmpty
            && clean.extra.isEmpty
    }
}

struct SecretSettings: Codable, Equatable {
    var storageMode: SecretStorageMode = .keychain
    var commands: SecretCommands = SecretCommands()
    var environment: SecretEnvironment = SecretEnvironment()

    init(storageMode: SecretStorageMode = .keychain,
         commands: SecretCommands = SecretCommands(),
         environment: SecretEnvironment = SecretEnvironment()) {
        self.storageMode = storageMode
        self.commands = commands
        self.environment = environment
    }

    enum CodingKeys: String, CodingKey {
        case storageMode, commands, environment
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        storageMode = try container.decodeIfPresent(SecretStorageMode.self, forKey: .storageMode) ?? .keychain
        commands = try container.decodeIfPresent(SecretCommands.self, forKey: .commands) ?? SecretCommands()
        environment = try container.decodeIfPresent(SecretEnvironment.self, forKey: .environment) ?? SecretEnvironment()
    }
}

enum SecretKey: String, CaseIterable {
    case routerPlusInference
    case routerPlusManagement
    case openRouter
    case anthropicAdmin
    case openAIAdmin
    case deepSeek
    case moonshot
    case zai
    case minimax
    case synthetic
    case elevenLabs
    case cursor
    case githubToken
    case together
    case fireworks
    case stability
    case deepgram
    case vercel

    var account: String { rawValue }

    var label: String {
        switch self {
        case .routerPlusInference: return T("RouterPlus (inférence)", "RouterPlus (inference)")
        case .routerPlusManagement: return "RouterPlus (management)"
        case .openRouter: return "OpenRouter"
        case .anthropicAdmin: return "Anthropic (admin)"
        case .openAIAdmin: return "OpenAI (admin)"
        case .deepSeek: return "DeepSeek"
        case .moonshot: return "Moonshot Kimi"
        case .zai: return "Z.ai GLM"
        case .minimax: return "MiniMax"
        case .synthetic: return "Synthetic"
        case .elevenLabs: return "ElevenLabs"
        case .cursor: return "Cursor"
        case .githubToken: return "GitHub"
        case .together: return "Together AI"
        case .fireworks: return "Fireworks AI"
        case .stability: return "Stability AI"
        case .deepgram: return "Deepgram"
        case .vercel: return "Vercel"
        }
    }

    var defaultEnvironmentName: String {
        switch self {
        case .routerPlusInference: return "ROUTERPLUS_INFERENCE_KEY"
        case .routerPlusManagement: return "ROUTERPLUS_MANAGEMENT_KEY"
        case .openRouter: return "OPENROUTER_API_KEY"
        case .anthropicAdmin: return "ANTHROPIC_ADMIN_KEY"
        case .openAIAdmin: return "OPENAI_ADMIN_KEY"
        case .deepSeek: return "DEEPSEEK_API_KEY"
        case .moonshot: return "MOONSHOT_API_KEY"
        case .zai: return "ZAI_API_KEY"
        case .minimax: return "MINIMAX_API_KEY"
        case .synthetic: return "SYNTHETIC_API_KEY"
        case .elevenLabs: return "ELEVENLABS_API_KEY"
        case .cursor: return "CURSOR_API_KEY"
        case .githubToken: return "GITHUB_TOKEN"
        case .together: return "TOGETHER_API_KEY"
        case .fireworks: return "FIREWORKS_API_KEY"
        case .stability: return "STABILITY_API_KEY"
        case .deepgram: return "DEEPGRAM_API_KEY"
        case .vercel: return "VERCEL_TOKEN"
        }
    }

    var provider: ProviderID {
        switch self {
        case .routerPlusInference, .routerPlusManagement: return .routerPlus
        case .openRouter: return .openRouter
        case .anthropicAdmin: return .anthropic
        case .openAIAdmin: return .openAI
        case .deepSeek: return .deepSeek
        case .moonshot: return .moonshot
        case .zai: return .zai
        case .minimax: return .minimax
        case .synthetic: return .synthetic
        case .elevenLabs: return .elevenLabs
        case .cursor: return .cursor
        case .githubToken: return .githubCopilot
        case .together: return .together
        case .fireworks: return .fireworks
        case .stability: return .stability
        case .deepgram: return .deepgram
        case .vercel: return .vercel
        }
    }
}

// MARK: - macOS Keychain

protocol SecretStore {
    func read(_ key: SecretKey) throws -> String?
    func write(_ value: String, for key: SecretKey) throws
    func delete(_ key: SecretKey) throws
    func deleteAll() throws
}

enum SecretStoreError: LocalizedError {
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .keychain(let status):
            let detail = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
            return T("Trousseau macOS : \(detail)", "macOS Keychain: \(detail)")
        }
    }
}

/// macOS Keychain storage (classic login keychain, not synced to iCloud).
/// The app that creates the item is automatically authorized: no prompt
/// while the binary keeps the same signing identity. An ad hoc rebuild changes
/// the fingerprint and may trigger a one-time authorization prompt.
final class KeychainSecretStore: SecretStore {
    let service: String

    init(service: String = AppIdentity.keychainService) {
        self.service = service
    }

    private func baseQuery(_ key: SecretKey) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.account,
            kSecAttrSynchronizable as String: false
        ]
    }

    func read(_ key: SecretKey) throws -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw SecretStoreError.keychain(status) }
        guard let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ value: String, for key: SecretKey) throws {
        let data = Data(value.utf8)
        let query = baseQuery(key)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrLabel as String: "guez · \(key.label)",
            kSecAttrDescription as String: "guez API key",
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        if updateStatus != errSecItemNotFound { throw SecretStoreError.keychain(updateStatus) }

        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrLabel as String] = "guez · \(key.label)"
        add[kSecAttrDescription as String] = "guez API key"
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw SecretStoreError.keychain(addStatus) }
    }

    func delete(_ key: SecretKey) throws {
        let status = SecItemDelete(baseQuery(key) as CFDictionary)
        if status == errSecSuccess || status == errSecItemNotFound { return }
        throw SecretStoreError.keychain(status)
    }

    func deleteAll() throws {
        for key in SecretKey.allCases {
            try delete(key)
        }
    }
}

/// In-memory store for tests and demo mode.
final class InMemorySecretStore: SecretStore {
    private var values: [SecretKey: String] = [:]

    func read(_ key: SecretKey) throws -> String? { values[key] }
    func write(_ value: String, for key: SecretKey) throws { values[key] = value }
    func delete(_ key: SecretKey) throws { values.removeValue(forKey: key) }
    func deleteAll() throws { values.removeAll() }
}

// MARK: - External commands (password managers)

enum SecretCommandRunner {
    /// Provider environment variables a user command may read to print a key.
    static let allowedEnvPrefixes = [
        "GROK_", "XAI_", "OPENROUTER_", "ROUTERPLUS_",
        "ANTHROPIC_", "OPENAI_", "DEEPSEEK_", "MOONSHOT_", "ZAI_", "MINIMAX_",
        "SYNTHETIC_", "ELEVENLABS_", "CURSOR_", "GITHUB_", "GH_", "TOGETHER_",
        "FIREWORKS_", "STABILITY_", "DEEPGRAM_", "VERCEL_"
    ]

    /// Runs a user-configured command and returns its first non-empty stdout line.
    /// Error output is redacted before being shown.
    static func run(_ command: String, timeout: TimeInterval = 15) -> Result<String, Error> {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(ProviderFailure.message(T("Commande vide.", "Empty command.")))
        }
        let result = ProcessRunner.run(executable: "/bin/sh", arguments: ["-c", trimmed], timeout: timeout,
                                       allowedEnvPrefixes: SecretCommandRunner.allowedEnvPrefixes,
                                       includePasswordManagerEnv: true)
        if result.timedOut {
            return .failure(ProviderFailure.message(T("Commande expirée.", "Command timed out.")))
        }
        if let launchError = result.launchError {
            return .failure(ProviderFailure.message(T("Commande impossible : \(launchError)", "Command failed: \(launchError)")))
        }
        guard result.exitCode == 0 else {
            let line = SecretRedactor.redact(result.firstErrorLine)
            return .failure(ProviderFailure.message(T("Commande échouée (code \(result.exitCode)) : \(line)", "Command failed (code \(result.exitCode)): \(line)")))
        }
        let output = result.stdout
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""
        guard !output.isEmpty else {
            return .failure(ProviderFailure.message(T("La commande n'a renvoyé aucune clé.", "Command returned no key.")))
        }
        return .success(output)
    }
}

// MARK: - Message redaction

enum SecretRedactor {
    private static let patterns = [
        "sk-or-v1-[A-Za-z0-9_-]+",
        "sk-ant-[A-Za-z0-9_-]+",
        "sk-proj-[A-Za-z0-9_-]+",
        "tm_vk_[A-Za-z0-9_-]+",
        "tm_mk_[A-Za-z0-9_-]+",
        "sk-[A-Za-z0-9_-]{16,}",
        "gh[pousr]_[A-Za-z0-9]{20,}",
        "github_pat_[A-Za-z0-9_]{20,}",
        "xox[baprs]-[A-Za-z0-9-]+",
        "AIza[0-9A-Za-z_-]{20,}",
        "AKIA[0-9A-Z]{16}",
        "fw_[A-Za-z0-9_-]{16,}",
        "Bearer\\s+[A-Za-z0-9._-]+",
        "Token\\s+[A-Za-z0-9._-]{16,}"
    ]

    static func redact(_ text: String) -> String {
        var result = text
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "[redacted]")
        }
        return result
    }
}
