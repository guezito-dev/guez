import Foundation
import Security

// MARK: - Secret model

struct Credentials: Codable, Equatable {
    var routerPlusInferenceKey: String = ""
    var routerPlusManagementKey: String = ""
    var openRouterKey: String = ""

    func trimmed() -> Credentials {
        Credentials(
            routerPlusInferenceKey: routerPlusInferenceKey.trimmingCharacters(in: .whitespacesAndNewlines),
            routerPlusManagementKey: routerPlusManagementKey.trimmingCharacters(in: .whitespacesAndNewlines),
            openRouterKey: openRouterKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInferenceKey.isEmpty
            && clean.routerPlusManagementKey.isEmpty
            && clean.openRouterKey.isEmpty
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

    func trimmed() -> SecretCommands {
        SecretCommands(
            routerPlusInference: routerPlusInference.trimmingCharacters(in: .whitespacesAndNewlines),
            routerPlusManagement: routerPlusManagement.trimmingCharacters(in: .whitespacesAndNewlines),
            openRouter: openRouter.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInference.isEmpty
            && clean.routerPlusManagement.isEmpty
            && clean.openRouter.isEmpty
    }
}

struct SecretEnvironment: Codable, Equatable {
    var routerPlusInference: String = "ROUTERPLUS_INFERENCE_KEY"
    var routerPlusManagement: String = "ROUTERPLUS_MANAGEMENT_KEY"
    var openRouter: String = "OPENROUTER_API_KEY"

    func trimmed() -> SecretEnvironment {
        SecretEnvironment(
            routerPlusInference: routerPlusInference.trimmingCharacters(in: .whitespacesAndNewlines),
            routerPlusManagement: routerPlusManagement.trimmingCharacters(in: .whitespacesAndNewlines),
            openRouter: openRouter.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var isEmpty: Bool {
        let clean = trimmed()
        return clean.routerPlusInference.isEmpty
            && clean.routerPlusManagement.isEmpty
            && clean.openRouter.isEmpty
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

    var account: String { rawValue }

    var label: String {
        switch self {
        case .routerPlusInference: return T("RouterPlus (inférence)", "RouterPlus (inference)")
        case .routerPlusManagement: return "RouterPlus (management)"
        case .openRouter: return "OpenRouter"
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
    /// Runs a user-configured command and returns its first non-empty stdout line.
    /// Error output is redacted before being shown.
    static func run(_ command: String, timeout: TimeInterval = 15) -> Result<String, Error> {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(ProviderFailure.message(T("Commande vide.", "Empty command.")))
        }
        let result = ProcessRunner.run(executable: "/bin/sh", arguments: ["-c", trimmed], timeout: timeout,
                                       allowedEnvPrefixes: ["GROK_", "XAI_", "OPENROUTER_", "ROUTERPLUS_"],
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
        "Bearer\\s+[A-Za-z0-9._-]+"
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
