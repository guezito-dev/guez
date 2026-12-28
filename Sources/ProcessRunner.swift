import Foundation

struct ProcessResult {
    var exitCode: Int32
    var stdout: String
    var stderr: String
    var timedOut: Bool
    var launchError: String?

    var succeeded: Bool { launchError == nil && !timedOut && exitCode == 0 }

    var firstErrorLine: String {
        if let launchError { return launchError }
        if timedOut { return "délai dépassé" }
        let lines = stderr
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.first ?? "code de sortie \(exitCode)"
    }
}

private final class DataBox {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

enum ProcessRunner {
    /// Environnement minimal pour les CLI enfants : on ne transmet pas les variables
    /// de session OpenCode (OPENCODE_*, PWD, OLDPWD) qui poussent opencode-cli à scanner
    /// des volumes réseau et dossiers protégés, ce qui déclenche des demandes TCC attribuées à guez.
    static func childEnvironment(from parent: [String: String],
                                 home: String,
                                 workingDirectory: String,
                                 overrides: [String: String]? = nil,
                                 includePasswordManagerEnv: Bool = false) -> [String: String] {
        var env: [String: String] = [:]
        let keep = ["HOME", "USER", "LOGNAME", "TMPDIR", "SHELL", "LANG", "LC_ALL", "LC_CTYPE", "TERM",
                    "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "SSH_AUTH_SOCK"]
        for key in keep {
            if let value = parent[key] { env[key] = value }
        }
        // Variables d'authentification des CLI uniquement, sans les variables de session OpenCode.
        let cliPrefixes = ["GROK_", "XAI_", "OPENROUTER_", "ROUTERPLUS_"]
        for (key, value) in parent where cliPrefixes.contains(where: { key.hasPrefix($0) }) {
            env[key] = value
        }
        // Les variables des gestionnaires de mots de passe ne sont transmises qu'aux commandes
        // externes configurées par l'utilisateur, jamais aux CLI des fournisseurs.
        if includePasswordManagerEnv {
            let pmPrefixes = ["OP_", "BW_", "PASSWORD_STORE_", "KEEPASSXC_", "RBW_", "GOPASS_",
                              "PROTON_PASS_", "PASS_", "VAULT_"]
            let pmKeys: Set<String> = ["GNUPGHOME", "GPG_TTY"]
            for (key, value) in parent where pmKeys.contains(key) || pmPrefixes.contains(where: { key.hasPrefix($0) }) {
                env[key] = value
            }
        }
        let extraPath = "/opt/homebrew/bin:/usr/local/bin:\(home)/.local/bin:\(home)/.grok/bin"
        env["PATH"] = [extraPath, parent["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        env["HOME"] = home
        env["PWD"] = workingDirectory
        if let overrides {
            for (key, value) in overrides { env[key] = value }
        }
        return env
    }

    static func run(executable: String,
                    arguments: [String],
                    environment: [String: String]? = nil,
                    timeout: TimeInterval = 20,
                    includePasswordManagerEnv: Bool = false) -> ProcessResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ProcessResult(exitCode: -1, stdout: "", stderr: "",
                                 timedOut: false, launchError: "exécutable introuvable")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        // Répertoire de travail local et neutre : ne jamais hériter d'un dossier situé sur un volume réseau,
        // ni de la racine ou du dossier personnel, où opencode-cli énumère /Library et /Volumes.
        try? AppPaths.ensureSupportDirectory()
        let workingDirectory = AppPaths.supportDirectory.path
        process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)

        let home = NSHomeDirectory()
        process.environment = childEnvironment(from: ProcessInfo.processInfo.environment, home: home,
                                               workingDirectory: workingDirectory, overrides: environment,
                                               includePasswordManagerEnv: includePasswordManagerEnv)

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let outBox = DataBox()
        let errBox = DataBox()
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            } else {
                outBox.append(chunk)
            }
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            } else {
                errBox.append(chunk)
            }
        }

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exitSemaphore.signal() }

        do {
            try process.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            return ProcessResult(exitCode: -1, stdout: "", stderr: "",
                                 timedOut: false, launchError: error.localizedDescription)
        }

        var timedOut = false
        if exitSemaphore.wait(timeout: .now() + max(0.2, timeout)) == .timedOut {
            timedOut = true
            process.terminate()
            if exitSemaphore.wait(timeout: .now() + 2.0) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exitSemaphore.wait(timeout: .now() + 1.0)
            }
        }

        // Laisse aux handlers le temps de vider les tubes, sans attendre un EOF
        // qu'un processus enfant pourrait retenir.
        Thread.sleep(forTimeInterval: 0.15)
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil

        let stdout = String(data: outBox.get(), encoding: .utf8) ?? ""
        let stderr = String(data: errBox.get(), encoding: .utf8) ?? ""
        let exitCode: Int32 = timedOut ? -2 : process.terminationStatus

        return ProcessResult(exitCode: exitCode, stdout: stdout, stderr: stderr,
                             timedOut: timedOut, launchError: nil)
    }

    static func stripANSI(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\u{001B}\\[[0-9;?]*[ -/]*[@-~]") else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
    }

    static func decodeJSONObject(_ text: String) -> [String: Any]? {
        let cleaned = stripANSI(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = cleaned.data(using: .utf8) else { return nil }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return object
        }
        // Certains CLI préfixent la sortie JSON par des lignes de log : on tente la première accolade.
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end {
            let slice = String(cleaned[start...end])
            if let data = slice.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                return object
            }
        }
        return nil
    }
}

enum ExecutableLocator {
    static func findExecutable(names: [String], candidates: [String] = []) -> String? {
        let fm = FileManager.default
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        let home = NSHomeDirectory()
        let dirs = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin",
                    "\(home)/.grok/bin", "/usr/bin", "/bin"]
        for dir in dirs {
            for name in names {
                let path = dir + "/" + name
                if fm.isExecutableFile(atPath: path) { return path }
            }
        }
        return nil
    }

    static func findOpenCodeCLI(override: String? = nil) -> String? {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        if let override = AppConfig.cleanPath(override), fm.isExecutableFile(atPath: override) {
            return override
        }
        if let override = ProcessInfo.processInfo.environment["GUEZ_OPENCODE_CLI"],
           fm.isExecutableFile(atPath: override) {
            return override
        }

        var found: [(path: String, date: Date)] = []
        let base = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support", isDirectory: true)
        if let entries = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for entry in entries {
                let name = entry.lastPathComponent.lowercased()
                guard name.contains("opencode") else { continue }
                let cliDir = entry.appendingPathComponent("cli", isDirectory: true)
                guard let versions = try? fm.contentsOfDirectory(at: cliDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
                for version in versions {
                    let candidate = version.appendingPathComponent("opencode-cli").path
                    if fm.isExecutableFile(atPath: candidate) {
                        let attrs = try? fm.attributesOfItem(atPath: candidate)
                        let date = (attrs?[.modificationDate] as? Date) ?? Date.distantPast
                        found.append((candidate, date))
                    }
                }
            }
        }
        if let newest = found.sorted(by: { $0.date > $1.date }).first {
            return newest.path
        }
        let extra = [
            "\(home)/.opencode/bin/opencode-cli",
            "\(home)/.opencode/bin/opencode",
            "/Applications/OpenCode.app/Contents/Resources/opencode-cli",
            "/Applications/OpenCode.app/Contents/MacOS/opencode-cli"
        ]
        return findExecutable(names: ["opencode-cli", "opencode"], candidates: extra)
    }

    static func findGrokCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        if let override = AppConfig.cleanPath(override), FileManager.default.isExecutableFile(atPath: override) {
            return override
        }
        if let override = ProcessInfo.processInfo.environment["GUEZ_GROK_CLI"],
           FileManager.default.isExecutableFile(atPath: override) {
            return override
        }
        return findExecutable(names: ["grok"], candidates: [
            "\(home)/.local/bin/grok",
            "\(home)/.grok/bin/grok",
            "/opt/homebrew/bin/grok",
            "/usr/local/bin/grok"
        ])
    }
}
