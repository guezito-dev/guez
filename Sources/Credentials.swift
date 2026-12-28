import Foundation
import Combine

@MainActor
final class CredentialsStore: ObservableObject {
    /// Clés en mémoire. En mode Trousseau, elles sont écrites dans le Trousseau macOS.
    /// En mode environnement ou commande, elles sont résolues à la demande et jamais écrites sur disque.
    @Published var credentials: Credentials {
        didSet {
            guard credentials != oldValue, !isApplying else { return }
            if !isDemo && storageMode == .keychain {
                saveKeychain()
            }
            changeToken += 1
        }
    }

    @Published var storageMode: SecretStorageMode {
        didSet {
            guard storageMode != oldValue, !isApplying else { return }
            if !isDemo {
                handleStorageModeChange()
            }
            changeToken += 1
        }
    }

    @Published var commands: SecretCommands {
        didSet {
            guard commands != oldValue, !isApplying else { return }
            commandCache = nil
            if !isDemo { saveSettings() }
            changeToken += 1
        }
    }

    @Published var environment: SecretEnvironment {
        didSet {
            guard environment != oldValue, !isApplying else { return }
            if !isDemo { saveSettings() }
            changeToken += 1
        }
    }

    /// Incrémenté uniquement sur une action utilisateur, jamais lors d'une résolution interne.
    @Published private(set) var changeToken: Int = 0
    @Published var status: String?
    @Published var isResolving: Bool = false
    @Published var storageWarning: String?

    private let store: SecretStore
    private let settingsURL: URL
    private let plaintextURL: URL
    private let environmentProvider: () -> [String: String]
    private let commandCacheTTL: TimeInterval
    private let isDemo: Bool
    private var commandCache: (credentials: Credentials, date: Date)?
    private var isApplying = false

    init(store: SecretStore = KeychainSecretStore(),
         settingsURL: URL = AppPaths.secretSettingsURL,
         plaintextURL: URL = AppPaths.credentialsURL,
         demo: Bool = false,
         migratePlaintext: Bool = true,
         environmentProvider: @escaping () -> [String: String] = { ProcessInfo.processInfo.environment },
         commandCacheTTL: TimeInterval = 300) {
        self.store = store
        self.settingsURL = settingsURL
        self.plaintextURL = plaintextURL
        self.environmentProvider = environmentProvider
        self.commandCacheTTL = commandCacheTTL
        self.isDemo = demo
        if demo {
            self.credentials = Credentials()
            self.storageMode = .keychain
            self.commands = SecretCommands()
            self.environment = SecretEnvironment()
            return
        }

        var settings = AppPaths.loadSecretSettings(from: settingsURL)
        // Un ancien credentials.json en clair est migré vers le Trousseau puis supprimé.
        let forcedKeychain = migratePlaintext && FileManager.default.fileExists(atPath: plaintextURL.path)
        if forcedKeychain {
            settings.storageMode = .keychain
        }
        self.storageMode = settings.storageMode
        self.commands = settings.commands
        self.environment = settings.environment
        self.credentials = Credentials()

        if settings.storageMode == .keychain {
            if migratePlaintext {
                migratePlaintextIfNeeded()
            }
            loadFromKeychain()
        }
        if forcedKeychain {
            saveSettings()
        }
    }

    /// Vrai si au moins une clé est réellement disponible dans le mode courant.
    var isConfigured: Bool {
        switch storageMode {
        case .keychain:
            return !credentials.trimmed().isEmpty
        case .command:
            return !commands.trimmed().isEmpty
        case .environment:
            let names = environment.trimmed()
            let env = environmentProvider()
            let values = [names.routerPlusInference, names.routerPlusManagement, names.openRouter]
            return values.contains { name in
                guard !name.isEmpty, let value = env[name] else { return false }
                return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    // MARK: Lecture / écriture

    private func loadFromKeychain() {
        var loaded = Credentials()
        do {
            loaded.openRouterKey = try store.read(.openRouter) ?? ""
            loaded.routerPlusInferenceKey = try store.read(.routerPlusInference) ?? ""
            loaded.routerPlusManagementKey = try store.read(.routerPlusManagement) ?? ""
            isApplying = true
            credentials = loaded
            isApplying = false
            storageWarning = nil
        } catch {
            storageWarning = error.localizedDescription
        }
    }

    private func saveKeychain() {
        do {
            try writeOrDelete(credentials.openRouterKey, for: .openRouter)
            try writeOrDelete(credentials.routerPlusInferenceKey, for: .routerPlusInference)
            try writeOrDelete(credentials.routerPlusManagementKey, for: .routerPlusManagement)
            storageWarning = nil
        } catch {
            storageWarning = error.localizedDescription
        }
    }

    private func writeOrDelete(_ value: String, for key: SecretKey) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try store.delete(key)
        } else {
            try store.write(trimmed, for: key)
        }
    }

    private func saveSettings() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let settings = SecretSettings(storageMode: storageMode, commands: commands, environment: environment)
        guard let data = try? encoder.encode(settings) else { return }
        try? AppPaths.writePrivateFile(data, to: settingsURL, permissions: 0o600)
    }

    private func handleStorageModeChange() {
        saveSettings()
        commandCache = nil
        if storageMode != .keychain {
            // Quitter le Trousseau supprime les clés qui y étaient stockées.
            do {
                try store.deleteAll()
                isApplying = true
                credentials = Credentials()
                isApplying = false
                storageWarning = nil
                switch storageMode {
                case .environment:
                    status = T("Clés supprimées du Trousseau. Les variables d'environnement sont utilisées.",
                               "Keys removed from Keychain. Environment variables are used.")
                case .command:
                    status = T("Clés supprimées du Trousseau. Les commandes externes sont utilisées.",
                               "Keys removed from Keychain. External commands are used.")
                case .keychain:
                    break
                }
            } catch {
                storageWarning = error.localizedDescription
            }
        } else {
            loadFromKeychain()
            status = T("Saisissez les clés à stocker dans le Trousseau.",
                       "Enter the keys to store in Keychain.")
        }
    }

    private func migratePlaintextIfNeeded() {
        let url = plaintextURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Credentials.self, from: data) else {
            storageWarning = T("Le fichier credentials.json n'a pas pu être lu et reste en clair.",
                               "credentials.json could not be read and remains in plaintext.")
            return
        }
        do {
            // Ne jamais supprimer une clé déjà présente dans le Trousseau si le fichier
            // ancien a un champ vide : seules les valeurs non vides sont écrites.
            let clean = decoded.trimmed()
            if !clean.openRouterKey.isEmpty { try store.write(clean.openRouterKey, for: .openRouter) }
            if !clean.routerPlusInferenceKey.isEmpty { try store.write(clean.routerPlusInferenceKey, for: .routerPlusInference) }
            if !clean.routerPlusManagementKey.isEmpty { try store.write(clean.routerPlusManagementKey, for: .routerPlusManagement) }
            AppPaths.secureRemove(at: url)
            isApplying = true
            credentials = decoded
            isApplying = false
            status = T("Clés migrées vers le Trousseau macOS.", "Keys migrated to macOS Keychain.")
        } catch {
            storageWarning = T("Migration des clés impossible : \(error.localizedDescription)",
                               "Could not migrate keys: \(error.localizedDescription)")
        }
    }

    // MARK: Résolution

    /// Renvoie les clés utilisables pour une actualisation. En mode environnement ou commande,
    /// les clés restent en mémoire uniquement.
    func resolve() async -> Credentials {
        switch storageMode {
        case .keychain:
            return credentials.trimmed()
        case .environment:
            return resolveEnvironment()
        case .command:
            return await resolveCommands()
        }
    }

    func resolveEnvironment() -> Credentials {
        let names = environment.trimmed()
        let env = environmentProvider()
        func value(_ name: String) -> String {
            guard !name.isEmpty, let raw = env[name] else { return "" }
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let resolved = Credentials(
            routerPlusInferenceKey: value(names.routerPlusInference),
            routerPlusManagementKey: value(names.routerPlusManagement),
            openRouterKey: value(names.openRouter)
        )
        isApplying = true
        credentials = resolved
        isApplying = false
        if resolved.isEmpty {
            status = T("Aucune clé trouvée dans les variables d'environnement.",
                       "No key found in the environment variables.")
        } else {
            status = T("Clés lues depuis les variables d'environnement.",
                       "Keys read from the environment variables.")
        }
        return resolved.trimmed()
    }

    private func resolveCommands() async -> Credentials {
        if let cache = commandCache, Date().timeIntervalSince(cache.date) < commandCacheTTL {
            return cache.credentials
        }
        let cmds = commands.trimmed()
        guard !cmds.isEmpty else {
            isApplying = true
            credentials = Credentials()
            isApplying = false
            return Credentials()
        }

        isResolving = true
        let outcome = await Task.detached(priority: .userInitiated) { () -> (Credentials, [String]) in
            var resolved = Credentials()
            var failures: [String] = []

            func resolveOne(_ command: String, _ label: String, _ assign: (String) -> Void) {
                guard !command.isEmpty else { return }
                switch SecretCommandRunner.run(command) {
                case .success(let value):
                    assign(value)
                case .failure(let error):
                    let message = SecretRedactor.redact(error.localizedDescription)
                    failures.append("\(label) : \(message)")
                }
            }

            resolveOne(cmds.openRouter, T("OpenRouter", "OpenRouter")) { resolved.openRouterKey = $0 }
            resolveOne(cmds.routerPlusInference, T("RouterPlus (inférence)", "RouterPlus (inference)")) { resolved.routerPlusInferenceKey = $0 }
            resolveOne(cmds.routerPlusManagement, "RouterPlus (management)") { resolved.routerPlusManagementKey = $0 }
            return (resolved, failures)
        }.value

        isResolving = false
        isApplying = true
        credentials = outcome.0
        isApplying = false
        if outcome.1.isEmpty {
            commandCache = (outcome.0.trimmed(), Date())
            status = T("Clés récupérées par commande.", "Keys retrieved by command.")
        } else {
            commandCache = nil
            status = outcome.1.joined(separator: " · ")
        }
        return outcome.0.trimmed()
    }

    // MARK: Actions utilisateur

    func clearAllSecrets() {
        if !isDemo {
            do {
                try store.deleteAll()
            } catch {
                storageWarning = error.localizedDescription
            }
        }
        commandCache = nil
        isApplying = true
        credentials = Credentials()
        commands = SecretCommands()
        environment = SecretEnvironment()
        isApplying = false
        saveSettings()
        status = T("Clés et commandes effacées.", "Keys and commands cleared.")
        changeToken += 1
    }

    func reloadKeys() async {
        commandCache = nil
        _ = await resolve()
    }
}
