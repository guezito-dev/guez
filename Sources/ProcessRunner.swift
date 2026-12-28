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
        if timedOut { return T("délai dépassé", "timed out") }
        let lines = stderr
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.first ?? T("code de sortie \(exitCode)", "exit code \(exitCode)")
    }
}

private final class DataBox {
    private let lock = NSLock()
    private let limit: Int
    private var data = Data()

    init(limit: Int) {
        self.limit = limit
    }

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        let remaining = limit - data.count
        if remaining > 0 {
            data.append(chunk.prefix(remaining))
        }
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

enum ProcessRunner {
    /// Minimal environment for child CLIs: OpenCode session variables
    /// (OPENCODE_*, PWD, OLDPWD) are not passed because they make opencode-cli scan
    /// network volumes and protected folders, triggering TCC prompts attributed to guez.
    static func childEnvironment(from parent: [String: String],
                                 home: String,
                                 workingDirectory: String,
                                 overrides: [String: String]? = nil,
                                 allowedEnvPrefixes: [String] = [],
                                 includePasswordManagerEnv: Bool = false) -> [String: String] {
        var env: [String: String] = [:]
        let keep = ["HOME", "USER", "LOGNAME", "TMPDIR", "SHELL", "LANG", "LC_ALL", "LC_CTYPE", "TERM",
                    "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME"]
        for key in keep {
            if let value = parent[key] { env[key] = value }
        }
        // Only the auth variables explicitly allowed for this child are passed.
        for (key, value) in parent where allowedEnvPrefixes.contains(where: { key.hasPrefix($0) }) {
            env[key] = value
        }
        // Password manager variables are passed only to user-configured
        // external commands, never to provider CLIs.
        if includePasswordManagerEnv {
            let pmPrefixes = ["OP_", "BW_", "PASSWORD_STORE_", "KEEPASSXC_", "RBW_", "GOPASS_",
                              "PROTON_PASS_", "PASS_", "VAULT_"]
            let pmKeys: Set<String> = ["GNUPGHOME", "GPG_TTY", "SSH_AUTH_SOCK"]
            for (key, value) in parent where pmKeys.contains(key) || pmPrefixes.contains(where: { key.hasPrefix($0) }) {
                env[key] = value
            }
        }
        let extraPath = "/opt/homebrew/bin:/usr/local/bin:\(home)/.local/bin:\(home)/.grok/bin:\(home)/.npm-global/bin:\(home)/.bun/bin:\(home)/.cargo/bin:\(home)/.volta/bin:\(home)/.amp/bin:\(home)/.cursor/bin"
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
                    allowedEnvPrefixes: [String] = [],
                    includePasswordManagerEnv: Bool = false) -> ProcessResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ProcessResult(exitCode: -1, stdout: "", stderr: "",
                                 timedOut: false, launchError: T("exécutable introuvable", "executable not found"))
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        // Local, neutral working directory: never inherit a network volume folder,
        // root or home folder, where opencode-cli scans /Library and /Volumes.
        try? AppPaths.ensureSupportDirectory()
        let workingDirectory = AppPaths.supportDirectory.path
        process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)

        let home = NSHomeDirectory()
        process.environment = childEnvironment(from: ProcessInfo.processInfo.environment, home: home,
                                               workingDirectory: workingDirectory, overrides: environment,
                                               allowedEnvPrefixes: allowedEnvPrefixes,
                                               includePasswordManagerEnv: includePasswordManagerEnv)

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let outBox = DataBox(limit: 2 * 1024 * 1024)
        let errBox = DataBox(limit: 256 * 1024)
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

        // Give handlers time to drain the pipes without waiting for EOF
        // that a child process might hold open.
        Thread.sleep(forTimeInterval: 0.15)
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil

        let stdout = String(data: outBox.get(), encoding: .utf8) ?? ""
        let stderr = String(data: errBox.get(), encoding: .utf8) ?? ""
        let exitCode: Int32 = timedOut ? -2 : process.terminationStatus

        return ProcessResult(exitCode: exitCode, stdout: stdout, stderr: stderr,
                             timedOut: timedOut, launchError: nil)
    }

    /// Runs a short-lived interactive CLI: writes `stdinText`, then stops as soon as
    /// `stopWhen` matches the accumulated stdout (or the process exits / times out).
    static func runSession(executable: String,
                           arguments: [String],
                           stdinText: String,
                           timeout: TimeInterval = 20,
                           allowedEnvPrefixes: [String] = [],
                           closeStdinAfterWrite: Bool = false,
                           stopWhen: ((String) -> Bool)? = nil) -> ProcessResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ProcessResult(exitCode: -1, stdout: "", stderr: "",
                                 timedOut: false, launchError: T("exécutable introuvable", "executable not found"))
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        try? AppPaths.ensureSupportDirectory()
        let workingDirectory = AppPaths.supportDirectory.path
        process.currentDirectoryURL = URL(fileURLWithPath: workingDirectory)

        let home = NSHomeDirectory()
        process.environment = childEnvironment(from: ProcessInfo.processInfo.environment, home: home,
                                               workingDirectory: workingDirectory, overrides: nil,
                                               allowedEnvPrefixes: allowedEnvPrefixes,
                                               includePasswordManagerEnv: false)

        let outPipe = Pipe()
        let errPipe = Pipe()
        let inPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = inPipe

        let outBox = DataBox(limit: 2 * 1024 * 1024)
        let errBox = DataBox(limit: 256 * 1024)
        let stateLock = NSLock()
        var stoppedEarly = false
        let exitSemaphore = DispatchSemaphore(value: 0)

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            outBox.append(chunk)
            guard let stopWhen else { return }
            stateLock.lock()
            let already = stoppedEarly
            stateLock.unlock()
            if !already, stopWhen(String(decoding: outBox.get(), as: UTF8.self)) {
                stateLock.lock()
                stoppedEarly = true
                stateLock.unlock()
                process.terminate()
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
        process.terminationHandler = { _ in exitSemaphore.signal() }

        do {
            try process.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            return ProcessResult(exitCode: -1, stdout: "", stderr: "",
                                 timedOut: false, launchError: error.localizedDescription)
        }

        if let data = stdinText.data(using: .utf8) {
            try? inPipe.fileHandleForWriting.write(contentsOf: data)
        }
        if closeStdinAfterWrite {
            try? inPipe.fileHandleForWriting.close()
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
        try? inPipe.fileHandleForWriting.close()

        Thread.sleep(forTimeInterval: 0.15)
        outPipe.fileHandleForReading.readabilityHandler = nil
        errPipe.fileHandleForReading.readabilityHandler = nil

        let stdout = String(data: outBox.get(), encoding: .utf8) ?? ""
        let stderr = String(data: errBox.get(), encoding: .utf8) ?? ""
        stateLock.lock()
        let early = stoppedEarly
        stateLock.unlock()
        let exitCode: Int32 = timedOut ? -2 : (early ? 0 : process.terminationStatus)
        return ProcessResult(exitCode: exitCode, stdout: stdout, stderr: stderr,
                             timedOut: timedOut, launchError: nil)
    }

    static func containsJSONRPCResponse(_ text: String, id: Int) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: "\"id\"\\s*:\\s*\(id)\\b") else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    static func jsonRPCResponse(from text: String, id: Int) -> [String: Any]? {
        for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let responseID = (object["id"] as? NSNumber)?.intValue, responseID == id {
                return object
            }
        }
        return nil
    }

    static func jsonRPCResponse(fromFrames text: String, id: Int) -> [String: Any]? {
        for frame in parseContentLengthFrames(text) {
            guard let object = try? JSONSerialization.jsonObject(with: frame) as? [String: Any] else { continue }
            if let responseID = (object["id"] as? NSNumber)?.intValue, responseID == id {
                return object
            }
        }
        return nil
    }

    static func jsonRPCErrorMessage(_ response: [String: Any]) -> String? {
        guard let error = response["error"], !(error is NSNull) else { return nil }
        if let object = error as? [String: Any], let message = object["message"] as? String {
            return message
        }
        return String(describing: error)
    }

    static func parseContentLengthFrames(_ text: String) -> [Data] {
        let data = Data(text.utf8)
        let separator = Data("\r\n\r\n".utf8)
        var frames: [Data] = []
        var index = data.startIndex
        while index < data.endIndex {
            guard let headerEnd = data.range(of: separator, in: index..<data.endIndex) else { break }
            let header = String(decoding: data[index..<headerEnd.lowerBound], as: UTF8.self)
            var length: Int?
            for line in header.split(separator: "\r\n") {
                let parts = line.split(separator: ":", maxSplits: 1)
                if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                    length = Int(parts[1].trimmingCharacters(in: .whitespaces))
                }
            }
            guard let length, length >= 0 else { break }
            let bodyStart = headerEnd.upperBound
            guard let bodyEnd = data.index(bodyStart, offsetBy: length, limitedBy: data.endIndex) else { break }
            frames.append(Data(data[bodyStart..<bodyEnd]))
            index = bodyEnd
        }
        return frames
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
        // Some CLIs prefix JSON output with log lines: try from the first brace.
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
                    "\(home)/.grok/bin", "\(home)/.npm-global/bin", "\(home)/.bun/bin",
                    "\(home)/.cargo/bin", "\(home)/.volta/bin", "\(home)/.amp/bin",
                    "\(home)/.cursor/bin", "/usr/bin", "/bin"]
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

    private static func findLocalCLI(override: String?, env: String, names: [String], candidates: [String] = []) -> String? {
        let fm = FileManager.default
        if let override = AppConfig.cleanPath(override), fm.isExecutableFile(atPath: override) {
            return override
        }
        if let envValue = ProcessInfo.processInfo.environment[env], fm.isExecutableFile(atPath: envValue) {
            return envValue
        }
        return findExecutable(names: names, candidates: candidates)
    }

    static func findAntigravityCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_ANTIGRAVITY_CLI", names: ["agy"], candidates: [
            "\(home)/.local/bin/agy",
            "\(home)/.antigravity/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ])
    }

    static func findCodexCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_CODEX_CLI", names: ["codex"], candidates: [
            "\(home)/.local/bin/codex",
            "\(home)/.npm-global/bin/codex",
            "\(home)/.bun/bin/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex"
        ])
    }

    static func findCopilotCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_COPILOT_CLI", names: ["copilot"], candidates: [
            "\(home)/.local/bin/copilot",
            "\(home)/.npm-global/bin/copilot",
            "/opt/homebrew/bin/copilot",
            "/usr/local/bin/copilot"
        ])
    }

    static func findCursorCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_CURSOR_CLI", names: ["cursor-agent"], candidates: [
            "\(home)/.local/bin/cursor-agent",
            "\(home)/.cursor/bin/cursor-agent",
            "/opt/homebrew/bin/cursor-agent",
            "/usr/local/bin/cursor-agent"
        ])
    }

    static func findAmpCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_AMP_CLI", names: ["amp"], candidates: [
            "\(home)/.local/bin/amp",
            "\(home)/.amp/bin/amp",
            "/opt/homebrew/bin/amp",
            "/usr/local/bin/amp"
        ])
    }

    static func findKiroCLI(override: String? = nil) -> String? {
        let home = NSHomeDirectory()
        return findLocalCLI(override: override, env: "GUEZ_KIRO_CLI", names: ["kiro-cli"], candidates: [
            "\(home)/.local/bin/kiro-cli",
            "/opt/homebrew/bin/kiro-cli",
            "/usr/local/bin/kiro-cli"
        ])
    }
}
