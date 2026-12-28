import Foundation
import Security

// MARK: - Shared parsing helpers

private func parseNumber(_ raw: Any?) -> Double? {
    if let number = raw as? NSNumber { return number.doubleValue }
    if let text = raw as? String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "%", with: "")
        return Double(cleaned)
    }
    return nil
}

private func parseEpochDate(_ raw: Any?) -> Date? {
    if let number = raw as? NSNumber {
        let value = number.doubleValue
        guard value > 0 else { return nil }
        return Date(timeIntervalSince1970: value > 1_000_000_000_000 ? value / 1000.0 : value)
    }
    if let text = raw as? String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let number = Double(trimmed) {
            guard number > 0 else { return nil }
            return Date(timeIntervalSince1970: number > 1_000_000_000_000 ? number / 1000.0 : number)
        }
        return Formatting.parseISO(trimmed)
    }
    return nil
}

/// Returns capture groups (index 0 is the whole match) for the first match.
private func firstMatch(_ pattern: String,
                        in text: String,
                        options: NSRegularExpression.Options = [.caseInsensitive]) -> [String]? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range) else { return nil }
    var groups: [String] = []
    for index in 0..<match.numberOfRanges {
        if let r = Range(match.range(at: index), in: text) {
            groups.append(String(text[r]))
        } else {
            groups.append("")
        }
    }
    return groups
}

private func combinedOutput(_ result: ProcessResult) -> String {
    [result.stdout, result.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
}

// MARK: - Antigravity

enum AntigravityProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Antigravity illisible. Réessayez plus tard.", "Unreadable Antigravity response. Try again later."))
        }
        if let status = root["status"] as? String, status.uppercased() != "SUCCESS" {
            let detail = (root["error"] as? String) ?? status
            throw ProviderFailure.message("Antigravity : \(String(detail.prefix(140)))")
        }
        let command = root["command"] as? [String: Any]
        let payload = command?["data"] as? [String: Any]
        let groups = payload?["groups"] as? [[String: Any]] ?? []
        var meters: [Meter] = []
        for group in groups {
            let groupName = (group["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Antigravity"
            let buckets = group["buckets"] as? [[String: Any]] ?? []
            for (index, bucket) in buckets.enumerated() {
                if (bucket["disabled"] as? Bool) == true { continue }
                guard let fraction = parseNumber(bucket["remaining_fraction"]) else { continue }
                let remaining = Formatting.clampPercent(fraction * 100)
                let used = Formatting.clampPercent(100 - remaining)
                let window = (bucket["window"] as? String) ?? ""
                let bucketName = (bucket["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let windowLabel: String
                switch window.lowercased() {
                case "5h": windowLabel = "5 h"
                case "weekly": windowLabel = T("semaine", "week")
                case "monthly": windowLabel = T("mois", "month")
                default: windowLabel = window
                }
                let label = [groupName, bucketName ?? windowLabel]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                let bucketID = (bucket["id"] as? String) ?? "\(index)"
                var resetDate: Date?
                if let resets = parseEpochDate(bucket["reset_time"]), resets.timeIntervalSince1970 >= 86_400 {
                    resetDate = resets
                }
                meters.append(Meter(
                    id: "antigravity-\(groupName)-\(bucketID)",
                    label: label.isEmpty ? groupName : label,
                    usedPercent: used,
                    remainingPercent: remaining,
                    resetsAt: resetDate,
                    limited: remaining <= 0.0001,
                    detail: nil
                ))
            }
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune donnée d'usage Antigravity disponible.", "No Antigravity usage data available."))
        }
        return quotaReading(provider: .antigravity, plan: nil, meters: meters, now: now)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findAntigravityCLI(override: config.antigravityCLIPath) else {
            throw ProviderFailure.message(T("Antigravity (agy) n'est pas installé sur ce Mac.", "Antigravity (agy) is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: ["usage", "--json"], timeout: 25)
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Antigravity met trop de temps à répondre.", "Antigravity is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Antigravity.", "Could not launch Antigravity."))
        }
        guard result.exitCode == 0 else {
            throw ProviderFailure.message("Antigravity : \(String(result.firstErrorLine.prefix(140)))")
        }
        guard let data = result.stdout.data(using: .utf8),
              !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderFailure.message(T("Antigravity n'a rien renvoyé.", "Antigravity returned nothing."))
        }
        return try parse(data, now: Date())
    }
}

// MARK: - Codex

enum CodexProvider {
    static var authFileURL: URL {
        if let home = ProcessInfo.processInfo.environment["CODEX_HOME"], !home.isEmpty {
            return URL(fileURLWithPath: home).appendingPathComponent("auth.json")
        }
        return URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".codex/auth.json")
    }

    static func localAuth() -> (accessToken: String, accountID: String?)? {
        guard let data = try? Data(contentsOf: authFileURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let token = tokens["access_token"] as? String, !token.isEmpty else { return nil }
        let accountID = (tokens["account_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (token, accountID?.isEmpty == true ? nil : accountID)
    }

    static func hasLocalAuth() -> Bool {
        localAuth() != nil
    }

    static func parseAppServer(_ text: String, now: Date = Date()) throws -> ProviderReading {
        guard let response = ProcessRunner.jsonRPCResponse(from: text, id: 2) else {
            throw ProviderFailure.message(T("Codex n'a pas renvoyé de limites.", "Codex returned no limits."))
        }
        if let message = ProcessRunner.jsonRPCErrorMessage(response) {
            throw ProviderFailure.message("Codex : \(String(message.prefix(140)))")
        }
        guard let result = response["result"] as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Codex illisible.", "Unreadable Codex response."))
        }
        var rateLimits = result["rateLimits"] as? [String: Any]
        if rateLimits == nil, let byID = result["rateLimitsByLimitId"] as? [String: Any] {
            rateLimits = byID.values.compactMap { $0 as? [String: Any] }.first
        }
        guard let rateLimits else {
            throw ProviderFailure.message(T("Aucune limite Codex disponible.", "No Codex limits available."))
        }
        let resetCredits = parseNumber((result["rateLimitResetCredits"] as? [String: Any])?["availableCount"])
        return try parseRateLimits(rateLimits, resetCredits: resetCredits, now: now)
    }

    static func parseRateLimits(_ rateLimits: [String: Any],
                                resetCredits: Double? = nil,
                                now: Date = Date()) throws -> ProviderReading {
        var meters: [Meter] = []
        let keys: [(String, String, String)] = [
            ("primary", "5h", T("Fenêtre 5 h", "5 h window")),
            ("secondary", "weekly", T("Semaine", "Week"))
        ]
        for (key, fallbackID, fallbackLabel) in keys {
            guard let window = rateLimits[key] as? [String: Any] else { continue }
            guard let usedRaw = parseNumber(window["usedPercent"]) else { continue }
            let used = Formatting.clampPercent(usedRaw)
            let remaining = Formatting.clampPercent(100 - used)
            let minutes = parseNumber(window["windowDurationMins"])
            let windowID: String
            let label: String
            if let minutes {
                if abs(minutes - 300) < 1 {
                    windowID = "5h"; label = T("Fenêtre 5 h", "5 h window")
                } else if abs(minutes - 10080) < 1 {
                    windowID = "weekly"; label = T("Semaine", "Week")
                } else if abs(minutes - 43200) < 1 {
                    windowID = "monthly"; label = T("Mois", "Month")
                } else {
                    windowID = "window-\(Int(minutes))"; label = "\(Int(minutes)) min"
                }
            } else {
                windowID = fallbackID; label = fallbackLabel
            }
            let resets = parseEpochDate(window["resetsAt"])
            meters.append(Meter(id: windowID, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: used >= 100, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune limite Codex disponible.", "No Codex limits available."))
        }
        let plan = (rateLimits["planType"] as? String)?.capitalized
        var notes: [String] = []
        if let resetCredits, resetCredits > 0 {
            notes.append(T("\(Int(resetCredits)) réinitialisations disponibles", "\(Int(resetCredits)) resets available"))
        }
        return quotaReading(provider: .codex, plan: plan, meters: meters, now: now, notes: notes)
    }

    static func parseWham(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Codex illisible.", "Unreadable Codex response."))
        }
        let rateLimit = (root["rate_limit"] as? [String: Any]) ?? (root["rateLimit"] as? [String: Any])
        guard let rateLimit else {
            throw ProviderFailure.message(T("Aucune limite Codex disponible.", "No Codex limits available."))
        }
        var meters: [Meter] = []
        let keys: [(String, String, String)] = [
            ("primary_window", "5h", T("Fenêtre 5 h", "5 h window")),
            ("secondary_window", "weekly", T("Semaine", "Week"))
        ]
        for (key, fallbackID, fallbackLabel) in keys {
            guard let window = rateLimit[key] as? [String: Any] else { continue }
            guard let usedRaw = parseNumber(window["used_percent"]) else { continue }
            let used = Formatting.clampPercent(usedRaw)
            let remaining = Formatting.clampPercent(100 - used)
            let seconds = parseNumber(window["limit_window_seconds"])
            let windowID: String
            let label: String
            if let seconds {
                if abs(seconds - 18000) < 1 {
                    windowID = "5h"; label = T("Fenêtre 5 h", "5 h window")
                } else if abs(seconds - 604800) < 1 {
                    windowID = "weekly"; label = T("Semaine", "Week")
                } else if abs(seconds - 2592000) < 1 {
                    windowID = "monthly"; label = T("Mois", "Month")
                } else {
                    windowID = "window-\(Int(seconds / 60))"; label = "\(Int(seconds / 60)) min"
                }
            } else {
                windowID = fallbackID; label = fallbackLabel
            }
            let resets = parseEpochDate(window["reset_at"])
            meters.append(Meter(id: windowID, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: used >= 100, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune limite Codex disponible.", "No Codex limits available."))
        }
        let plan = (root["plan_type"] as? String)?.capitalized
        return quotaReading(provider: .codex, plan: plan, meters: meters, now: now)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        var cliError: String?
        if let cli = ExecutableLocator.findCodexCLI(override: config.codexCLIPath) {
            let input = [
                "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"clientInfo\":{\"name\":\"guez\",\"version\":\"1.3\"}}}",
                "{\"jsonrpc\":\"2.0\",\"method\":\"initialized\",\"params\":{}}",
                "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"account/rateLimits/read\",\"params\":{}}"
            ].joined(separator: "\n") + "\n"
            let result = await Task.detached(priority: .utility) {
                ProcessRunner.runSession(executable: cli, arguments: ["app-server"], stdinText: input, timeout: 20,
                                         stopWhen: { ProcessRunner.containsJSONRPCResponse($0, id: 2) })
            }.value
            if result.timedOut {
                cliError = T("Codex met trop de temps à répondre.", "Codex is taking too long to respond.")
            } else if result.launchError != nil {
                cliError = T("Impossible de lancer Codex.", "Could not launch Codex.")
            } else if let response = ProcessRunner.jsonRPCResponse(from: result.stdout, id: 2) {
                if let message = ProcessRunner.jsonRPCErrorMessage(response) {
                    cliError = message
                } else if let reading = try? parseAppServer(result.stdout, now: Date()) {
                    return reading
                }
            }
        }
        if let auth = localAuth() {
            var headers = [
                "Authorization": "Bearer \(auth.accessToken)",
                "User-Agent": "codex_cli_rs/0.0.0"
            ]
            if let accountID = auth.accountID { headers["ChatGPT-Account-Id"] = accountID }
            guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else {
                throw ProviderFailure.message(T("Adresse du service Codex invalide.", "Invalid Codex service address."))
            }
            let (data, status) = try await HTTPClient.request(url: url, headers: headers)
            if status == 401 || status == 403 {
                throw ProviderFailure.message(T("Session Codex expirée. Relancez codex pour vous reconnecter.", "Codex session expired. Run codex to sign in again."))
            }
            guard (200..<300).contains(status) else { throw ProviderFailure.http(status) }
            return try parseWham(data, now: Date())
        }
        if let cliError {
            throw ProviderFailure.message("Codex : \(String(cliError.prefix(140)))")
        }
        throw ProviderFailure.message(T("Codex n'est pas installé ou connecté sur ce Mac.", "Codex is not installed or signed in on this Mac."))
    }
}

// MARK: - Copilot CLI

enum CopilotCLIProvider {
    static func frame(id: Int, method: String, params: [String: Any] = [:]) -> String {
        let object: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [])) ?? Data()
        let body = String(decoding: data, as: UTF8.self)
        return "Content-Length: \(data.count)\r\n\r\n\(body)"
    }

    static func parse(_ text: String, now: Date = Date()) throws -> ProviderReading {
        guard let response = ProcessRunner.jsonRPCResponse(fromFrames: text, id: 2) else {
            throw ProviderFailure.message(T("Copilot CLI n'a pas renvoyé de quota.", "Copilot CLI returned no quota."))
        }
        if let message = ProcessRunner.jsonRPCErrorMessage(response) {
            throw ProviderFailure.message("Copilot CLI : \(String(message.prefix(140)))")
        }
        guard let result = response["result"] as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Copilot CLI illisible.", "Unreadable Copilot CLI response."))
        }
        var meters: [Meter] = []
        if let snapshots = result["quotaSnapshots"] as? [String: Any] {
            let order = ["premium_interactions", "chat", "completions"]
            let keys = order.filter { snapshots[$0] != nil } + snapshots.keys.filter { !order.contains($0) }.sorted()
            for key in keys {
                guard let snapshot = snapshots[key] as? [String: Any] else { continue }
                if (snapshot["isUnlimitedEntitlement"] as? Bool) == true { continue }
                let total = parseNumber(snapshot["entitlementRequests"])
                let used = parseNumber(snapshot["usedRequests"]) ?? 0
                if let total, total <= 0 { continue }
                let remainingPercent = parseNumber(snapshot["remainingPercentage"])
                let usedPercent: Double
                let remaining: Double
                if let total, total > 0 {
                    usedPercent = Formatting.clampPercent(used / total * 100)
                    remaining = Formatting.clampPercent(100 - usedPercent)
                } else if let remainingPercent {
                    remaining = Formatting.clampPercent(remainingPercent)
                    usedPercent = Formatting.clampPercent(100 - remaining)
                } else {
                    continue
                }
                let label: String
                switch key {
                case "premium_interactions": label = T("Requêtes premium", "Premium requests")
                case "chat": label = "Chat"
                case "completions": label = T("Complétions", "Completions")
                default: label = key.replacingOccurrences(of: "_", with: " ").capitalized
                }
                let resets = parseEpochDate(snapshot["resetDate"])
                let detail: String? = total.map {
                    T("\(Formatting.integer(used)) sur \(Formatting.integer($0))",
                      "\(Formatting.integer(used)) of \(Formatting.integer($0))")
                }
                meters.append(Meter(id: key, label: label, usedPercent: usedPercent, remainingPercent: remaining,
                                    resetsAt: resets, limited: remaining <= 0.0001, detail: detail))
            }
        }
        if meters.isEmpty, let rawMeters = result["meters"] as? [[String: Any]] {
            for (index, item) in rawMeters.enumerated() {
                if (item["isUnlimitedEntitlement"] as? Bool) == true { continue }
                let remainingPercent = parseNumber(item["remainingPercentage"] ?? item["remaining_percentage"])
                let total = parseNumber(item["entitlementRequests"] ?? item["limit"] ?? item["total"])
                let used = parseNumber(item["usedRequests"] ?? item["used"])
                let remaining: Double
                let usedPercent: Double
                if let remainingPercent {
                    remaining = Formatting.clampPercent(remainingPercent)
                    usedPercent = Formatting.clampPercent(100 - remaining)
                } else if let total, total > 0, let used {
                    usedPercent = Formatting.clampPercent(used / total * 100)
                    remaining = Formatting.clampPercent(100 - usedPercent)
                } else {
                    continue
                }
                let label = (item["name"] as? String) ?? (item["id"] as? String) ?? "Meter \(index + 1)"
                let resets = parseEpochDate(item["resetDate"] ?? item["reset_date"])
                meters.append(Meter(id: "meter-\(index)", label: label, usedPercent: usedPercent, remainingPercent: remaining,
                                    resetsAt: resets, limited: remaining <= 0.0001, detail: nil))
            }
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucun quota Copilot CLI disponible.", "No Copilot CLI quota available."))
        }
        return quotaReading(provider: .copilotCLI, plan: nil, meters: meters, now: now)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findCopilotCLI(override: config.copilotCLIPath) else {
            throw ProviderFailure.message(T("Copilot CLI n'est pas installé sur ce Mac.", "Copilot CLI is not installed on this Mac."))
        }
        let input = frame(id: 1, method: "connect") + frame(id: 2, method: "account.getQuota")
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.runSession(executable: cli, arguments: ["--headless", "--no-auto-update", "--stdio"],
                                     stdinText: input, timeout: 25,
                                     stopWhen: { ProcessRunner.jsonRPCResponse(fromFrames: $0, id: 2) != nil })
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Copilot CLI met trop de temps à répondre.", "Copilot CLI is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Copilot CLI.", "Could not launch Copilot CLI."))
        }
        return try parse(result.stdout, now: Date())
    }
}

// MARK: - Cursor CLI

enum CursorCLIProvider {
    static func parse(_ text: String, now: Date = Date()) throws -> ProviderReading {
        let clean = ProcessRunner.stripANSI(text).replacingOccurrences(of: "**", with: "")
        let lines = clean.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        var plan: String?
        var usedPercent: Double?
        var windowID = "monthly"
        var windowLabel = T("Limite mensuelle", "Monthly limit")
        var resetText: String?
        for line in lines {
            if let groups = firstMatch(#"Plan:\s*(.+)$"#, in: line) {
                let value = groups[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { plan = value }
            }
            if let groups = firstMatch(#"(Monthly|Weekly) limit:\s*([0-9.,]+)\s*%"#, in: line),
               let value = parseNumber(groups[2]) {
                usedPercent = Formatting.clampPercent(value)
                if groups[1].lowercased().hasPrefix("week") {
                    windowID = "weekly"
                    windowLabel = T("Limite hebdomadaire", "Weekly limit")
                } else {
                    windowID = "monthly"
                    windowLabel = T("Limite mensuelle", "Monthly limit")
                }
            }
            if let groups = firstMatch(#"Next reset:\s*(.+)$"#, in: line) {
                let value = groups[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { resetText = value }
            }
        }
        guard let used = usedPercent else {
            let lower = clean.lowercased()
            if lower.contains("not logged in") || lower.contains("login") || lower.contains("sign in") || lower.contains("unauthorized") {
                throw ProviderFailure.message(T("Cursor CLI n'est pas connecté. Lancez cursor-agent login.", "Cursor CLI is not signed in. Run cursor-agent login."))
            }
            throw ProviderFailure.message(T("Cursor CLI ne fournit pas de quota sur cette version.", "Cursor CLI does not report quota on this version."))
        }
        let remaining = Formatting.clampPercent(100 - used)
        let resets = resetText.flatMap { parseReset($0, now: now) }
        let meter = Meter(id: windowID, label: windowLabel,
                          usedPercent: used, remainingPercent: remaining, resetsAt: resets,
                          limited: used >= 100, detail: resetText)
        return quotaReading(provider: .cursorCLI, plan: plan, meters: [meter], now: now)
    }

    static func parseReset(_ raw: String, now: Date) -> Date? {
        // "January 6, 08:00" resolves to the next UTC occurrence.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Formatting.utcTimeZone
        formatter.dateFormat = "MMMM d, HH:mm"
        if let date = formatter.date(from: raw) {
            let calendar = Formatting.utcCalendar
            let comps = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
            let year = calendar.component(.year, from: now)
            var candidate = calendar.date(from: DateComponents(year: year, month: comps.month, day: comps.day,
                                                               hour: comps.hour, minute: comps.minute))
            if let value = candidate, value < now {
                candidate = calendar.date(from: DateComponents(year: year + 1, month: comps.month, day: comps.day,
                                                               hour: comps.hour, minute: comps.minute))
            }
            return candidate
        }
        return Formatting.parseISO(raw)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findCursorCLI(override: config.cursorCLIPath) else {
            throw ProviderFailure.message(T("Cursor CLI n'est pas installé sur ce Mac.", "Cursor CLI is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: ["usage"], timeout: 25)
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Cursor CLI met trop de temps à répondre.", "Cursor CLI is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Cursor CLI.", "Could not launch Cursor CLI."))
        }
        let output = combinedOutput(result)
        if let reading = try? parse(output, now: Date()) { return reading }
        if result.exitCode != 0 {
            throw ProviderFailure.message("Cursor CLI : \(String(result.firstErrorLine.prefix(140)))")
        }
        return try parse(output, now: Date())
    }
}

// MARK: - Amp

enum AmpProvider {
    static func parse(_ text: String, now: Date = Date()) throws -> ProviderReading {
        let clean = ProcessRunner.stripANSI(text).replacingOccurrences(of: "**", with: "")
        let lines = clean.split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let lower = clean.lowercased()
        if lower.contains("not logged in") || lower.contains("please sign in")
            || lower.contains("login required") || lower.contains("unauthenticated") {
            throw ProviderFailure.message(T("Amp n'est pas connecté. Lancez amp pour vous connecter.", "Amp is not signed in. Run amp to sign in."))
        }
        var meters: [Meter] = []
        var plan: String?
        var credits: Double?
        var workspaceNotes: [String] = []
        var accountNote: String?
        for line in lines {
            if line.hasPrefix("Signed in as ") {
                accountNote = String(line.dropFirst("Signed in as ".count))
                continue
            }
            if let groups = firstMatch(#"Amp Free:\s*\$([0-9.,]+)\s*/\s*\$([0-9.,]+)\s+remaining"#, in: line),
               let left = parseNumber(groups[1]), let limit = parseNumber(groups[2]), limit > 0 {
                let remaining = Formatting.clampPercent(left / limit * 100)
                let used = Formatting.clampPercent(100 - remaining)
                meters.append(Meter(
                    id: "amp-free",
                    label: "Amp Free",
                    usedPercent: used,
                    remainingPercent: remaining,
                    resetsAt: nil,
                    limited: remaining <= 0.0001,
                    detail: T("\(Formatting.usd(left)) restants sur \(Formatting.usd(limit))",
                              "\(Formatting.usd(left)) remaining of \(Formatting.usd(limit))")
                ))
                if plan == nil { plan = "Free" }
                continue
            }
            if let groups = firstMatch(#"Amp Free:\s*([0-9.]+)%\s+remaining"#, in: line),
               let remainingRaw = parseNumber(groups[1]) {
                let remaining = Formatting.clampPercent(remainingRaw)
                let used = Formatting.clampPercent(100 - remaining)
                meters.append(Meter(
                    id: "amp-free-daily",
                    label: "Amp Free",
                    usedPercent: used,
                    remainingPercent: remaining,
                    resetsAt: nil,
                    limited: remaining <= 0.0001,
                    detail: T("reset quotidien", "resets daily")
                ))
                if plan == nil { plan = "Free" }
                continue
            }
            if let groups = firstMatch(#"Amp\s+(.+?)\s+Tier:\s*agent usage\s+\$([0-9.,]+)\s+of\s+\$([0-9.,]+)\s+remaining"#, in: line),
               let left = parseNumber(groups[2]), let limit = parseNumber(groups[3]), limit > 0 {
                let planName = groups[1].trimmingCharacters(in: .whitespacesAndNewlines)
                let remaining = Formatting.clampPercent(left / limit * 100)
                let used = Formatting.clampPercent(100 - remaining)
                let resets = parsePeriodEnd(line) ?? parseRenewal(line, now: now)
                meters.append(Meter(
                    id: "amp-tier",
                    label: T("Agent", "Agent"),
                    usedPercent: used,
                    remainingPercent: remaining,
                    resetsAt: resets,
                    limited: remaining <= 0.0001,
                    detail: T("\(Formatting.usd(left)) restants sur \(Formatting.usd(limit))",
                              "\(Formatting.usd(left)) remaining of \(Formatting.usd(limit))")
                ))
                if (plan == nil || plan == "Free"), !planName.isEmpty { plan = planName }
                continue
            }
            if let groups = firstMatch(#"Amp\s+(.+?)\s+Subscription:\s*([0-9.]+)%\s+other usage and\s+([0-9.]+)%\s+orb usage remaining"#, in: line),
               let other = parseNumber(groups[2]), let orb = parseNumber(groups[3]) {
                let planName = groups[1].trimmingCharacters(in: .whitespacesAndNewlines)
                let resets = parseRenewal(line, now: now)
                let otherRemaining = Formatting.clampPercent(other)
                let orbRemaining = Formatting.clampPercent(orb)
                meters.append(Meter(id: "amp-other", label: T("Autre usage", "Other usage"),
                                    usedPercent: Formatting.clampPercent(100 - otherRemaining),
                                    remainingPercent: otherRemaining, resetsAt: resets,
                                    limited: otherRemaining <= 0.0001, detail: nil))
                meters.append(Meter(id: "amp-orb", label: "Orb",
                                    usedPercent: Formatting.clampPercent(100 - orbRemaining),
                                    remainingPercent: orbRemaining, resetsAt: resets,
                                    limited: orbRemaining <= 0.0001, detail: nil))
                if (plan == nil || plan == "Free"), !planName.isEmpty { plan = planName }
                continue
            }
            if let groups = firstMatch(#"Individual credits:\s*\$([0-9.,]+)"#, in: line),
               let value = parseNumber(groups[1]) {
                credits = value
                continue
            }
            if line.hasPrefix("Workspace "), let colon = line.firstIndex(of: ":") {
                let nameStart = line.index(line.startIndex, offsetBy: "Workspace ".count)
                let name = String(line[nameStart..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rest = String(line[line.index(after: colon)...])
                if let groups = firstMatch(#"\$([0-9.,]+)\s+remaining"#, in: rest),
                   let value = parseNumber(groups[1]) {
                    workspaceNotes.append(T("Workspace \(name) : \(Formatting.usd(value)) restants",
                                            "Workspace \(name): \(Formatting.usd(value)) remaining"))
                } else if rest.lowercased().contains("paid by your enterprise") {
                    workspaceNotes.append(T("Workspace \(name) : payé par l'entreprise",
                                            "Workspace \(name): paid by your enterprise"))
                }
            }
        }
        var notes: [String] = []
        if let accountNote, !accountNote.isEmpty { notes.append(accountNote) }
        if let credits {
            notes.append(T("Crédits individuels : \(Formatting.usd(credits)) restants",
                           "Individual credits: \(Formatting.usd(credits)) remaining"))
        }
        notes.append(contentsOf: workspaceNotes)
        if !meters.isEmpty {
            return quotaReading(provider: .amp, plan: plan, meters: meters, now: now, notes: notes)
        }
        if let credits {
            return balanceReading(provider: .amp, value: Formatting.usd(credits), limited: credits <= 0, now: now, notes: notes)
        }
        throw ProviderFailure.message(T("Aucune donnée d'usage Amp disponible.", "No Amp usage data available."))
    }

    private static func parsePeriodEnd(_ text: String) -> Date? {
        guard let groups = firstMatch(#"period\s+\d{4}-\d{2}-\d{2}\s+to\s+(\d{4}-\d{2}-\d{2})"#, in: text) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Formatting.utcTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: groups[1])
    }

    private static func parseRenewal(_ text: String, now: Date) -> Date? {
        guard let groups = firstMatch(#"resets upon renewal in\s+([0-9]+)\s+(day|days|month|months)"#, in: text),
              let count = Int(groups[1]) else { return nil }
        let calendar = Formatting.utcCalendar
        if groups[2].lowercased().hasPrefix("month") {
            return calendar.date(byAdding: .month, value: count, to: now)
        }
        return calendar.date(byAdding: .day, value: count, to: now)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findAmpCLI(override: config.ampCLIPath) else {
            throw ProviderFailure.message(T("Amp n'est pas installé sur ce Mac.", "Amp is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: ["usage"], timeout: 25)
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Amp met trop de temps à répondre.", "Amp is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Amp.", "Could not launch Amp."))
        }
        let output = combinedOutput(result)
        if let reading = try? parse(output, now: Date()) { return reading }
        if result.exitCode != 0 {
            throw ProviderFailure.message("Amp : \(String(result.firstErrorLine.prefix(140)))")
        }
        return try parse(output, now: Date())
    }
}

// MARK: - Kiro

enum KiroProvider {
    static func parse(_ text: String, now: Date = Date()) throws -> ProviderReading {
        let clean = ProcessRunner.stripANSI(text)
        let lower = clean.lowercased()
        if lower.contains("not logged in") || lower.contains("login required")
            || lower.contains("kiro-cli login") || lower.contains("oauth error") {
            throw ProviderFailure.message(T("Kiro CLI n'est pas connecté. Lancez kiro-cli login.", "Kiro CLI is not signed in. Run kiro-cli login."))
        }
        var plan: String?
        let planTrim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "┃|"))
        if let groups = firstMatch(#"Plan:\s*([^|\r\n]+)"#, in: clean) {
            let value = groups[1].trimmingCharacters(in: planTrim)
            if !value.isEmpty { plan = value }
        }
        if plan == nil, let groups = firstMatch(#"\|\s*(KIRO[^|\r\n]*)"#, in: clean) {
            let value = groups[1].trimmingCharacters(in: planTrim)
            if !value.isEmpty { plan = value }
        }
        var monthlyPercent: Double?
        if let groups = firstMatch(#"([0-9.]+)%\s*\(resets on\s*[0-9/]+\)"#, in: clean),
           let percent = parseNumber(groups[1]) {
            monthlyPercent = Formatting.clampPercent(percent)
        }
        if monthlyPercent == nil, let range = clean.range(of: "Monthly credits:", options: [.caseInsensitive]) {
            let tail = String(clean[range.upperBound...])
            if let groups = firstMatch(#"([0-9.]+)%"#, in: tail), let percent = parseNumber(groups[1]) {
                monthlyPercent = Formatting.clampPercent(percent)
            }
        }
        var covered: (used: Double, total: Double)?
        if let groups = firstMatch(#"\(([0-9.,]+)\s+of\s+([0-9.,]+)\s+covered in plan\)"#, in: clean),
           let used = parseNumber(groups[1]), let total = parseNumber(groups[2]) {
            covered = (used, total)
        }
        var resets: Date?
        if let groups = firstMatch(#"resets on\s*(\d{4}-\d{2}-\d{2})"#, in: clean) {
            resets = Formatting.parseISO(groups[1])
        } else if let groups = firstMatch(#"resets on\s*([0-9]{1,2})/([0-9]{1,2})"#, in: clean),
                  let month = Int(groups[1]), let day = Int(groups[2]) {
            resets = nextMonthDay(month: month, day: day, now: now)
        }
        var meters: [Meter] = []
        if let usedPercent = monthlyPercent ?? covered.flatMap({ $0.total > 0 ? $0.used / $0.total * 100 : nil }) {
            let used = Formatting.clampPercent(usedPercent)
            let remaining = Formatting.clampPercent(100 - used)
            let detail: String? = covered.map {
                T("\(Formatting.decimal($0.used)) sur \(Formatting.decimal($0.total)) couverts",
                  "\(Formatting.decimal($0.used)) of \(Formatting.decimal($0.total)) covered")
            }
            meters.append(Meter(id: "monthly", label: T("Crédits mensuels", "Monthly credits"),
                                usedPercent: used, remainingPercent: remaining, resetsAt: resets,
                                limited: used >= 100, detail: detail))
        }
        if let groups = firstMatch(#"([0-9.,]+)\s*/\s*([0-9.,]+)\s+credits used,\s*expires in\s+([0-9]+)\s+days?"#, in: clean),
           let usedRaw = parseNumber(groups[1]), let total = parseNumber(groups[2]), total > 0,
           let days = Int(groups[3]) {
            let used = Formatting.clampPercent(usedRaw / total * 100)
            let remaining = Formatting.clampPercent(100 - used)
            let expiry = Formatting.utcCalendar.date(byAdding: .day, value: days, to: now)
            meters.append(Meter(id: "bonus", label: T("Crédits bonus", "Bonus credits"),
                                usedPercent: used, remainingPercent: remaining, resetsAt: expiry,
                                limited: used >= 100,
                                detail: T("\(Formatting.decimal(usedRaw)) sur \(Formatting.decimal(total)) utilisés",
                                          "\(Formatting.decimal(usedRaw)) of \(Formatting.decimal(total)) used")))
        }
        guard !meters.isEmpty else {
            if lower.contains("managed by organization") || lower.contains("managed by admin") {
                throw ProviderFailure.message(T("Kiro est géré par votre organisation : usage indisponible.",
                                                "Kiro is managed by your organization: usage unavailable."))
            }
            throw ProviderFailure.message(T("Aucune donnée d'usage Kiro disponible.", "No Kiro usage data available."))
        }
        return quotaReading(provider: .kiro, plan: plan, meters: meters, now: now)
    }

    static func nextMonthDay(month: Int, day: Int, now: Date) -> Date? {
        let calendar = Formatting.utcCalendar
        let year = calendar.component(.year, from: now)
        var comps = DateComponents(year: year, month: month, day: day, hour: 0, minute: 0)
        if let date = calendar.date(from: comps), date >= now { return date }
        comps.year = year + 1
        return calendar.date(from: comps)
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findKiroCLI(override: config.kiroCLIPath) else {
            throw ProviderFailure.message(T("Kiro CLI n'est pas installé sur ce Mac.", "Kiro CLI is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: ["chat", "--no-interactive", "/usage"], timeout: 30)
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Kiro CLI met trop de temps à répondre.", "Kiro CLI is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Kiro CLI.", "Could not launch Kiro CLI."))
        }
        let output = combinedOutput(result)
        if let reading = try? parse(output, now: Date()) { return reading }
        if result.exitCode != 0 {
            throw ProviderFailure.message("Kiro : \(String(result.firstErrorLine.prefix(140)))")
        }
        return try parse(output, now: Date())
    }
}

// MARK: - Claude Code statusline bridge

enum ClaudeStatuslineBridge {
    static var claudeDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude", isDirectory: true)
    }
    static var settingsURL: URL { settingsURL(in: claudeDirectory) }
    static var backupURL: URL { backupURL(in: claudeDirectory) }
    static var scriptURL: URL { scriptURL(in: AppPaths.supportDirectory) }
    static var previousURL: URL { previousURL(in: AppPaths.supportDirectory) }
    static var statuslineURL: URL { statuslineURL(in: AppPaths.supportDirectory) }
    static var command: String { command(for: AppPaths.supportDirectory) }

    static func settingsURL(in claudeDirectory: URL) -> URL {
        claudeDirectory.appendingPathComponent("settings.json")
    }
    static func backupURL(in claudeDirectory: URL) -> URL {
        claudeDirectory.appendingPathComponent("settings.json.guez-backup")
    }
    static func scriptURL(in supportDirectory: URL) -> URL {
        supportDirectory.appendingPathComponent("claude-statusline-bridge.sh")
    }
    static func previousURL(in supportDirectory: URL) -> URL {
        supportDirectory.appendingPathComponent("claude-statusline-previous.txt")
    }
    static func statuslineURL(in supportDirectory: URL) -> URL {
        supportDirectory.appendingPathComponent("claude-statusline.json")
    }
    static func command(for supportDirectory: URL) -> String {
        "/bin/sh \"\(scriptURL(in: supportDirectory).path)\""
    }

    static var isInstalled: Bool { checkInstalled() }

    static func checkInstalled(claudeDirectory: URL = ClaudeStatuslineBridge.claudeDirectory,
                               supportDirectory: URL = AppPaths.supportDirectory) -> Bool {
        let script = scriptURL(in: supportDirectory)
        guard FileManager.default.isExecutableFile(atPath: script.path),
              let data = try? Data(contentsOf: settingsURL(in: claudeDirectory)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let statusLine = root["statusLine"] as? [String: Any],
              let cmd = statusLine["command"] as? String else { return false }
        return cmd == command(for: supportDirectory)
    }

    static func install(claudeDirectory: URL = ClaudeStatuslineBridge.claudeDirectory,
                        supportDirectory: URL = AppPaths.supportDirectory) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: supportDirectory, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try fm.createDirectory(at: claudeDirectory, withIntermediateDirectories: true)
        let settings = settingsURL(in: claudeDirectory)
        let backup = backupURL(in: claudeDirectory)
        let script = scriptURL(in: supportDirectory)
        let previousFile = previousURL(in: supportDirectory)
        let statusFile = statuslineURL(in: supportDirectory)
        let bridgeCommand = command(for: supportDirectory)
        var root: [String: Any] = [:]
        if fm.fileExists(atPath: settings.path) {
            let data = try Data(contentsOf: settings)
            if !data.isEmpty {
                guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw ProviderFailure.message(T("Le fichier ~/.claude/settings.json est illisible.",
                                                    "~/.claude/settings.json is unreadable."))
                }
                root = parsed
            }
            if !fm.fileExists(atPath: backup.path) {
                try? data.write(to: backup, options: .atomic)
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
        }
        if let statusLine = root["statusLine"] as? [String: Any],
           let previous = statusLine["command"] as? String,
           !previous.isEmpty, previous != bridgeCommand {
            try? previous.write(to: previousFile, atomically: true, encoding: .utf8)
        }
        let scriptText = """
        #!/bin/sh
        umask 077
        input=$(cat)
        printf '%s' "$input" > "\(statusFile.path)"
        if [ -f "\(previousFile.path)" ]; then
          prev=$(cat "\(previousFile.path)")
          if [ -n "$prev" ]; then
            printf '%s' "$input" | /bin/sh -c "$prev"
            exit $?
          fi
        fi
        exit 0
        """
        try scriptText.write(to: script, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        root["statusLine"] = [
            "type": "command",
            "command": bridgeCommand,
            "refreshInterval": 60
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: settings, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)
    }

    static func uninstall(claudeDirectory: URL = ClaudeStatuslineBridge.claudeDirectory,
                          supportDirectory: URL = AppPaths.supportDirectory) throws {
        let fm = FileManager.default
        let settings = settingsURL(in: claudeDirectory)
        let script = scriptURL(in: supportDirectory)
        let previousFile = previousURL(in: supportDirectory)
        let bridgeCommand = command(for: supportDirectory)
        if fm.fileExists(atPath: settings.path),
           let data = try? Data(contentsOf: settings),
           var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let statusLine = root["statusLine"] as? [String: Any],
               let cmd = statusLine["command"] as? String, cmd == bridgeCommand {
                if let previous = try? String(contentsOf: previousFile, encoding: .utf8),
                   !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    root["statusLine"] = ["type": "command", "command": previous]
                } else {
                    root.removeValue(forKey: "statusLine")
                }
                if let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) {
                    try? out.write(to: settings, options: .atomic)
                    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)
                }
            }
        }
        try? fm.removeItem(at: script)
        try? fm.removeItem(at: previousFile)
    }
}

// MARK: - Claude Code

enum ClaudeCodeProvider {
    static var credentialsFileURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/.credentials.json")
    }

    static func readKeychainItem(service: String) -> (data: Data?, status: OSStatus) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (result as? Data, status)
    }

    static func hasLocalCredentialsFile() -> Bool {
        guard let data = try? Data(contentsOf: credentialsFileURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return false }
        return true
    }

    static func isReady(config: AppConfig) -> Bool {
        if ClaudeStatuslineBridge.isInstalled { return true }
        if FileManager.default.fileExists(atPath: ClaudeStatuslineBridge.statuslineURL.path) { return true }
        if config.resolvedClaudeCodeOAuth { return true }
        return hasLocalCredentialsFile()
    }

    static func parseStatusline(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderFailure.message(T("Statusline Claude Code illisible.", "Unreadable Claude Code statusline."))
        }
        guard let rateLimits = root["rate_limits"] as? [String: Any] else {
            throw ProviderFailure.message(T("La statusline Claude Code n'a pas encore fourni de limites. Lancez Claude Code (2.1 ou plus) et attendez la première réponse.",
                                            "Claude Code statusline has not reported limits yet. Run Claude Code (2.1 or later) and wait for the first response."))
        }
        var meters: [Meter] = []
        let keys: [(String, String, String)] = [
            ("five_hour", "5h", T("Fenêtre 5 h", "5 h window")),
            ("seven_day", "weekly", T("Semaine", "Week"))
        ]
        for (key, id, label) in keys {
            guard let window = rateLimits[key] as? [String: Any] else { continue }
            guard let usedRaw = parseNumber(window["used_percentage"]) else { continue }
            let used = Formatting.clampPercent(usedRaw)
            let remaining = Formatting.clampPercent(100 - used)
            let resets = parseEpochDate(window["resets_at"])
            meters.append(Meter(id: id, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: used >= 100, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("La statusline Claude Code n'a pas encore fourni de limites.",
                                            "Claude Code statusline has not reported limits yet."))
        }
        var notes: [String] = []
        if let model = root["model"] as? [String: Any],
           let name = model["display_name"] as? String, !name.isEmpty {
            notes.append(T("Modèle : \(name)", "Model: \(name)"))
        }
        return quotaReading(provider: .claudeCode, plan: nil, meters: meters, now: now, notes: notes)
    }

    static func parseOAuthUsage(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse OAuth Claude illisible.", "Unreadable Claude OAuth response."))
        }
        var meters: [Meter] = []
        let keys: [(String, String, String)] = [
            ("five_hour", "5h", T("Fenêtre 5 h", "5 h window")),
            ("seven_day", "weekly", T("Semaine", "Week"))
        ]
        for (key, id, label) in keys {
            guard let window = root[key] as? [String: Any] else { continue }
            guard let usedRaw = parseNumber(window["utilization"]) else { continue }
            let used = Formatting.clampPercent(usedRaw)
            let remaining = Formatting.clampPercent(100 - used)
            let resets = parseEpochDate(window["resets_at"])
            meters.append(Meter(id: id, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: used >= 100, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune donnée d'usage Claude Code disponible.", "No Claude Code usage data available."))
        }
        var notes: [String] = []
        if let extra = root["extra_usage"] as? [String: Any], (extra["is_enabled"] as? Bool) == true {
            let used = (parseNumber(extra["used_credits"]) ?? 0) / 100.0
            let limit = (parseNumber(extra["monthly_limit"]) ?? 0) / 100.0
            if limit > 0 {
                notes.append(T("Usage supplémentaire : \(Formatting.usd(used)) sur \(Formatting.usd(limit))",
                               "Extra usage: \(Formatting.usd(used)) of \(Formatting.usd(limit))"))
            }
        }
        return quotaReading(provider: .claudeCode, plan: nil, meters: meters, now: now, notes: notes)
    }

    static func parseStatuslineFile(now: Date = Date()) throws -> ProviderReading {
        let url = ClaudeStatuslineBridge.statuslineURL
        guard let data = try? Data(contentsOf: url) else {
            throw ProviderFailure.message(T("Statusline Claude Code introuvable. Installez le pont dans Comptes, puis lancez Claude Code.",
                                            "Claude Code statusline not found. Install the bridge in Accounts, then run Claude Code."))
        }
        return try parseStatusline(data, now: now)
    }

    static func fetchOAuth(now: Date = Date()) async throws -> ProviderReading {
        var data: Data?
        var keychainStatus: OSStatus = errSecSuccess
        if let fileData = try? Data(contentsOf: credentialsFileURL) {
            data = fileData
        } else {
            let result = readKeychainItem(service: "Claude Code-credentials")
            data = result.data
            keychainStatus = result.status
        }
        guard let data else {
            if keychainStatus != errSecItemNotFound && keychainStatus != errSecSuccess {
                throw ProviderFailure.message(T("Accès au trousseau Claude Code refusé. Autorisez guez ou relancez Claude Code.",
                                                "Claude Code Keychain access denied. Allow guez or run Claude Code again."))
            }
            throw ProviderFailure.message(T("Identifiants OAuth Claude Code introuvables. Lancez Claude Code pour vous connecter.",
                                            "Claude Code OAuth credentials not found. Run Claude Code to sign in."))
        }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else {
            throw ProviderFailure.message(T("Identifiants OAuth Claude Code illisibles.", "Unreadable Claude Code OAuth credentials."))
        }
        if let expires = parseEpochDate(oauth["expiresAt"]), expires < now {
            throw ProviderFailure.message(T("Session Claude Code expirée. Relancez Claude Code pour vous reconnecter.",
                                            "Claude Code session expired. Run Claude Code to sign in again."))
        }
        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else {
            throw ProviderFailure.message(T("Adresse du service Claude invalide.", "Invalid Claude service address."))
        }
        let headers = [
            "Authorization": "Bearer \(token)",
            "anthropic-beta": "oauth-2025-04-20",
            "User-Agent": "claude-cli/2.1.0 (external, cli)"
        ]
        let (responseData, status) = try await HTTPClient.request(url: url, headers: headers)
        if status == 401 || status == 403 {
            throw ProviderFailure.message(T("Jeton OAuth Claude Code refusé ou expiré. Relancez Claude Code.",
                                            "Claude Code OAuth token rejected or expired. Run Claude Code again."))
        }
        guard (200..<300).contains(status) else { throw ProviderFailure.http(status) }
        var reading = try parseOAuthUsage(responseData, now: now)
        if let subscription = oauth["subscriptionType"] as? String, !subscription.isEmpty {
            reading.plan = subscription.capitalized
        }
        return reading
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        let now = Date()
        if config.resolvedClaudeCodeOAuth {
            do {
                return try await fetchOAuth(now: now)
            } catch {
                if let reading = try? parseStatuslineFile(now: now) { return reading }
                throw error
            }
        }
        return try parseStatuslineFile(now: now)
    }
}

// MARK: - Gemini CLI OAuth

enum GeminiOAuthProvider {
    static var credentialsURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".gemini/oauth_creds.json")
    }

    static func hasCredentials() -> Bool {
        guard let data = try? Data(contentsOf: credentialsURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = root["access_token"] as? String, !token.isEmpty else { return false }
        return true
    }

    static func parseQuota(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Gemini illisible.", "Unreadable Gemini response."))
        }
        let buckets = root["buckets"] as? [[String: Any]] ?? []
        var byModel: [String: (remaining: Double, resets: Date?)] = [:]
        var order: [String] = []
        for bucket in buckets {
            guard let fraction = parseNumber(bucket["remainingFraction"]) else { continue }
            let model = (bucket["modelId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Gemini"
            let remaining = Formatting.clampPercent(fraction * 100)
            let resets = parseEpochDate(bucket["resetTime"])
            if let existing = byModel[model] {
                if remaining < existing.remaining {
                    byModel[model] = (remaining, resets ?? existing.resets)
                }
            } else {
                byModel[model] = (remaining, resets)
                order.append(model)
            }
        }
        let meters = order.compactMap { model -> Meter? in
            guard let item = byModel[model] else { return nil }
            return Meter(id: "gemini-\(model)", label: model,
                         usedPercent: Formatting.clampPercent(100 - item.remaining),
                         remainingPercent: item.remaining, resetsAt: item.resets,
                         limited: item.remaining <= 0.0001, detail: nil)
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucun quota Gemini disponible pour ce compte.", "No Gemini quota available for this account."))
        }
        return quotaReading(provider: .gemini, plan: nil, meters: meters, now: now)
    }

    static func fetch(now: Date = Date()) async throws -> ProviderReading {
        guard let data = try? Data(contentsOf: credentialsURL),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = root["access_token"] as? String, !token.isEmpty else {
            throw ProviderFailure.message(T("Identifiants OAuth Gemini CLI introuvables. Lancez gemini pour vous connecter.",
                                            "Gemini CLI OAuth credentials not found. Run gemini to sign in."))
        }
        if let expiry = parseEpochDate(root["expiry_date"]), expiry < now {
            throw ProviderFailure.message(T("Session Gemini CLI expirée. Relancez gemini pour vous reconnecter.",
                                            "Gemini CLI session expired. Run gemini to sign in again."))
        }
        let headers = ["Authorization": "Bearer \(token)"]
        guard let loadURL = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:loadCodeAssist") else {
            throw ProviderFailure.message(T("Adresse du service Gemini invalide.", "Invalid Gemini service address."))
        }
        let loadBody = try JSONSerialization.data(withJSONObject: [
            "metadata": ["ideType": "GEMINI_CLI", "pluginType": "GEMINI"]
        ])
        let (loadData, loadStatus) = try await HTTPClient.request(url: loadURL, method: "POST", headers: headers, body: loadBody)
        if loadStatus == 401 || loadStatus == 403 {
            throw ProviderFailure.message(T("Compte Gemini CLI non éligible ou session expirée. Les quotas OAuth Gemini CLI sont réservés aux comptes Workspace.",
                                            "Gemini CLI account not eligible or session expired. Gemini CLI OAuth quotas are limited to Workspace accounts."))
        }
        guard (200..<300).contains(loadStatus) else { throw ProviderFailure.http(loadStatus) }
        guard let loadRoot = try? JSONSerialization.jsonObject(with: loadData) as? [String: Any] else {
            throw ProviderFailure.message(T("Réponse Gemini illisible.", "Unreadable Gemini response."))
        }
        var projectID: String?
        if let project = loadRoot["cloudaicompanionProject"] as? String {
            projectID = project
        } else if let project = loadRoot["cloudaicompanionProject"] as? [String: Any] {
            projectID = project["id"] as? String
        }
        guard let projectID, !projectID.isEmpty else {
            throw ProviderFailure.message(T("Projet Gemini CLI introuvable pour ce compte.", "Gemini CLI project not found for this account."))
        }
        var plan: String?
        if let tier = loadRoot["currentTier"] as? [String: Any], let id = tier["id"] as? String, !id.isEmpty {
            plan = id
        } else if let paid = loadRoot["paidTier"] as? [String: Any], let id = paid["id"] as? String, !id.isEmpty {
            plan = id
        }
        guard let quotaURL = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota") else {
            throw ProviderFailure.message(T("Adresse du service Gemini invalide.", "Invalid Gemini service address."))
        }
        let quotaBody = try JSONSerialization.data(withJSONObject: ["project": projectID])
        let (quotaData, quotaStatus) = try await HTTPClient.request(url: quotaURL, method: "POST", headers: headers, body: quotaBody)
        if quotaStatus == 401 || quotaStatus == 403 {
            throw ProviderFailure.message(T("Compte Gemini CLI non éligible ou session expirée. Les quotas OAuth Gemini CLI sont réservés aux comptes Workspace.",
                                            "Gemini CLI account not eligible or session expired. Gemini CLI OAuth quotas are limited to Workspace accounts."))
        }
        guard (200..<300).contains(quotaStatus) else { throw ProviderFailure.http(quotaStatus) }
        var reading = try parseQuota(quotaData, now: now)
        if let plan { reading.plan = plan }
        return reading
    }
}
