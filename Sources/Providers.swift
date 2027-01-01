import Foundation

// MARK: - Errors and HTTP

enum ProviderFailure: Error, LocalizedError {
    case message(String)

    var message: String {
        switch self {
        case .message(let text): return text
        }
    }

    var errorDescription: String? { message }

    static func http(_ status: Int) -> ProviderFailure {
        switch status {
        case 400: return .message(T("Requête refusée. Réessayez plus tard.", "Request refused. Try again later."))
        case 401: return .message(T("Clé refusée. Vérifiez-la dans Comptes.", "Key rejected. Check it in Accounts."))
        case 403: return .message(T("Accès refusé. Vérifiez les droits de la clé dans Comptes.", "Access denied. Check the key permissions in Accounts."))
        case 404: return .message(T("Service introuvable. Réessayez plus tard.", "Service not found. Try again later."))
        case 429: return .message(T("Trop de requêtes. Nouvel essai automatique.", "Too many requests. Retrying automatically."))
        case 500...599: return .message(T("Service temporairement indisponible.", "Service temporarily unavailable."))
        default: return .message(T("Erreur du service (\(status)).", "Service error (\(status))."))
        }
    }

    static func url(_ error: URLError) -> ProviderFailure {
        switch error.code {
        case .timedOut: return .message(T("Le service met trop de temps à répondre.", "The service is taking too long to respond."))
        case .notConnectedToInternet: return .message(T("Pas de connexion Internet.", "No internet connection."))
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: return .message(T("Service injoignable. Vérifiez votre connexion.", "Service unreachable. Check your connection."))
        case .networkConnectionLost: return .message(T("Connexion interrompue. Nouvel essai automatique.", "Connection interrupted. Retrying automatically."))
        default: return .message(T("Erreur réseau. Vérifiez votre connexion.", "Network error. Check your connection."))
        }
    }
}

enum HTTPClient {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.waitsForConnectivity = false
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["Accept": "application/json", "User-Agent": "guez/1.3"]
        return URLSession(configuration: configuration)
    }()

    static func getJSON(url: URL, headers: [String: String] = [:]) async throws -> Data {
        try await send(url: url, method: "GET", headers: headers, body: nil)
    }

    static func postJSON(url: URL, headers: [String: String] = [:], body: Data) async throws -> Data {
        try await send(url: url, method: "POST", headers: headers, body: body)
    }

    /// Performs a request and returns the raw status code, for callers that
    /// need a specific message on 401 or 403 (OAuth sources).
    static func request(url: URL,
                        method: String = "GET",
                        headers: [String: String] = [:],
                        body: Data? = nil) async throws -> (data: Data, status: Int) {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("guez/1.3", forHTTPHeaderField: "User-Agent")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let body {
            request.httpBody = body
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ProviderFailure.message(T("Réponse du service invalide. Réessayez plus tard.", "Invalid service response. Try again later."))
            }
            return (data, http.statusCode)
        } catch let failure as ProviderFailure {
            throw failure
        } catch let urlError as URLError {
            throw ProviderFailure.url(urlError)
        } catch {
            throw ProviderFailure.message(T("Erreur réseau. Vérifiez votre connexion.", "Network error. Check your connection."))
        }
    }

    private static func send(url: URL, method: String, headers: [String: String], body: Data?) async throws -> Data {
        let (data, status) = try await request(url: url, method: method, headers: headers, body: body)
        guard (200..<300).contains(status) else {
            throw ProviderFailure.http(status)
        }
        return data
    }
}

// MARK: - OpenCode Go

struct OpenCodeGoResponse: Decodable {
    struct MeterDTO: Decodable {
        let percent: Double?
        let limited: Bool?
        let resetsAt: Double?
    }
    struct GoDTO: Decodable {
        let rolling: MeterDTO?
        let weekly: MeterDTO?
        let monthly: MeterDTO?
    }
    struct DataDTO: Decodable {
        let go: GoDTO?
    }
    let data: DataDTO?
    let go: GoDTO?
}

enum OpenCodeGoProvider {
    static let cliArguments = ["api", "--standalone", "GET", "/api/experimental/usage/limits"]

    static func parse(_ data: Data, config: AppConfig, now: Date = Date()) throws -> ProviderReading {
        let root: OpenCodeGoResponse
        do {
            root = try JSONDecoder().decode(OpenCodeGoResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse OpenCode Go illisible. Réessayez plus tard.", "Unreadable OpenCode Go response. Try again later."))
        }
        guard let go = root.data?.go ?? root.go else {
            throw ProviderFailure.message(T("Aucun forfait OpenCode Go trouvé sur ce Mac.", "No OpenCode Go plan found on this Mac."))
        }

        func makeMeter(_ dto: OpenCodeGoResponse.MeterDTO?, id: String, label: String) -> Meter? {
            guard let dto else { return nil }
            let percent = dto.percent ?? 0
            let used = Formatting.clampPercent(percent)
            let remaining = Formatting.clampPercent(100 - used)
            let resets = dto.resetsAt.map { Date(timeIntervalSince1970: $0 / 1000.0) }
            let limited = (dto.limited ?? false) || percent >= 100
            return Meter(id: id, label: label, usedPercent: used, remainingPercent: remaining,
                         resetsAt: resets, limited: limited, detail: nil)
        }

        let meters = [
            makeMeter(go.rolling, id: "rolling", label: T("Fenêtre 5 h", "5 h window")),
            makeMeter(go.weekly, id: "weekly", label: T("Semaine", "Week")),
            makeMeter(go.monthly, id: "monthly", label: T("Mois", "Month"))
        ].compactMap { $0 }

        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune donnée d'usage OpenCode Go disponible.", "No OpenCode Go usage data available."))
        }

        let limitedMeters = meters.filter { $0.limited }
        let isLimited = !limitedMeters.isEmpty

        let primary: Meter
        let primaryLabel: String
        switch config.goWindow {
        case .rolling:
            primary = meters.first(where: { $0.id == "rolling" }) ?? meters[0]
            primaryLabel = primary.label
        case .weekly:
            primary = meters.first(where: { $0.id == "weekly" }) ?? meters[0]
            primaryLabel = primary.label
        case .monthly:
            primary = meters.first(where: { $0.id == "monthly" }) ?? meters[0]
            primaryLabel = primary.label
        case .constrained:
            let pool = isLimited ? limitedMeters : meters
            primary = pool.min(by: { $0.remainingPercent < $1.remainingPercent }) ?? meters[0]
            primaryLabel = T("Fenêtre la plus contrainte", "Most constrained window")
        }

        let headline: String
        if isLimited {
            headline = T("Limité : ", "Limited: ") + limitedMeters.map { $0.label }.joined(separator: ", ")
        } else {
            headline = T("Aucune limite atteinte", "No limit reached")
        }

        return ProviderReading(
            provider: .openCodeGo,
            updatedAt: now,
            plan: nil,
            primaryLabel: primaryLabel,
            usedPercent: primary.usedPercent,
            remainingPercent: primary.remainingPercent,
            limited: isLimited,
            headline: headline,
            meters: meters,
            notes: [],
            error: nil
        )
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findOpenCodeCLI(override: config.openCodeCLIPath) else {
            throw ProviderFailure.message(T("OpenCode Go n'est pas installé sur ce Mac.", "OpenCode Go is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: cliArguments, timeout: 25,
                              allowedEnvPrefixes: ["OPENROUTER_", "ROUTERPLUS_"])
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("OpenCode Go met trop de temps à répondre.", "OpenCode Go is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer OpenCode Go.", "Could not launch OpenCode Go."))
        }
        guard result.exitCode == 0 else {
            throw ProviderFailure.message("OpenCode Go : \(String(result.firstErrorLine.prefix(140)))")
        }
        guard let data = result.stdout.data(using: .utf8), !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderFailure.message(T("OpenCode Go n'a rien renvoyé. Réessayez plus tard.", "OpenCode Go returned nothing. Try again later."))
        }
        return try parse(data, config: config, now: Date())
    }
}

// MARK: - Grok Ultra

struct GrokUsageDTO: Decodable {
    let status: String?
    let plan: String?
    let period: String?
    let usedPercent: Double?
    let resetsAt: String?
}

enum GrokProvider {
    static func periodLabel(_ period: String?) -> String {
        switch (period ?? "").lowercased() {
        case "weekly": return T("Pool hebdomadaire", "Weekly pool")
        case "monthly": return T("Pool mensuel", "Monthly pool")
        case "daily": return T("Pool quotidien", "Daily pool")
        case "": return T("Pool", "Pool")
        default: return T("Pool \(period ?? "")", "Pool \(period ?? "")")
        }
    }

    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let dto: GrokUsageDTO
        do {
            dto = try JSONDecoder().decode(GrokUsageDTO.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Grok Ultra illisible. Réessayez plus tard.", "Unreadable Grok Ultra response. Try again later."))
        }
        guard dto.status == "ok" else {
            throw ProviderFailure.message(T("Grok Ultra n'a pas renvoyé d'usage. Réessayez plus tard.", "Grok Ultra returned no usage. Try again later."))
        }
        guard let usedRaw = dto.usedPercent else {
            throw ProviderFailure.message(T("Usage Grok Ultra indisponible. Réessayez plus tard.", "Grok Ultra usage unavailable. Try again later."))
        }

        let used = Formatting.clampPercent(usedRaw)
        let remaining = Formatting.clampPercent(100 - used)
        let limited = remaining <= 0.0001
        let resets = Formatting.parseISO(dto.resetsAt)
        let label = periodLabel(dto.period)
        let plan = (dto.plan?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? dto.plan : nil

        let meter = Meter(
            id: "grok-pool",
            label: label,
            usedPercent: used,
            remainingPercent: remaining,
            resetsAt: resets,
            limited: limited,
            detail: nil
        )

        return ProviderReading(
            provider: .grokUltra,
            updatedAt: now,
            plan: plan,
            primaryLabel: label,
            usedPercent: used,
            remainingPercent: remaining,
            limited: limited,
            headline: T("\(Formatting.decimalPercent(used, digits: 1)) du pool utilisé", "\(Formatting.decimalPercent(used, digits: 1)) of pool used"),
            meters: [meter],
            notes: [],
            error: nil
        )
    }

    static func fetch(config: AppConfig) async throws -> ProviderReading {
        guard let cli = ExecutableLocator.findGrokCLI(override: config.grokCLIPath) else {
            throw ProviderFailure.message(T("Grok Ultra n'est pas installé sur ce Mac.", "Grok Ultra is not installed on this Mac."))
        }
        let result = await Task.detached(priority: .utility) {
            ProcessRunner.run(executable: cli, arguments: ["usage", "--json"], timeout: 35,
                              allowedEnvPrefixes: ["GROK_", "XAI_"])
        }.value
        if result.timedOut {
            throw ProviderFailure.message(T("Grok Ultra met trop de temps à répondre.", "Grok Ultra is taking too long to respond."))
        }
        if result.launchError != nil {
            throw ProviderFailure.message(T("Impossible de lancer Grok Ultra.", "Could not launch Grok Ultra."))
        }
        guard result.exitCode == 0 else {
            let line = result.firstErrorLine
            if line.lowercased().contains("signed in") {
                throw ProviderFailure.message(T("Grok n'est pas connecté. Ouvrez l'app Grok pour vous connecter.", "Grok is not signed in. Open the Grok app to sign in."))
            }
            throw ProviderFailure.message("Grok Ultra : \(String(line.prefix(140)))")
        }
        guard let object = ProcessRunner.decodeJSONObject(result.stdout),
              let data = try? JSONSerialization.data(withJSONObject: object) else {
            throw ProviderFailure.message(T("Réponse Grok Ultra illisible. Réessayez plus tard.", "Unreadable Grok Ultra response. Try again later."))
        }
        return try parse(data, now: Date())
    }
}

// MARK: - OpenRouter

struct OpenRouterResponse: Decodable {
    struct BudgetDTO: Decodable {
        let scope: String?
        let limit_usd: Double?
        let spend_usd: Double?
        let remaining_usd: Double?
        let reset_interval: String?
        let resets_at: String?
    }
    struct KeyDTO: Decodable {
        let limit: Double?
        let limit_remaining: Double?
        let limit_reset: String?
        let usage: Double?
        let usage_daily: Double?
        let usage_weekly: Double?
        let usage_monthly: Double?
        let budgets: [BudgetDTO]?
        let effective_budget: BudgetDTO?
    }
    let data: KeyDTO
}

struct OpenRouterCreditsResponse: Decodable {
    struct CreditsDTO: Decodable {
        let total_credits: Double?
        let total_usage: Double?
    }
    let data: CreditsDTO
}

struct OpenRouterBudget: Equatable {
    var scope: String
    var interval: String?
    var limit: Double
    var spend: Double
    var remaining: Double
    var resetsAt: Date?

    var usedPercent: Double { Formatting.clampPercent(limit > 0 ? spend / limit * 100 : 0) }
    var remainingPercent: Double { Formatting.clampPercent(limit > 0 ? remaining / limit * 100 : 0) }
}

enum OpenRouterProvider {
    static func scopeLabel(_ scope: String) -> String {
        switch scope {
        case "key_limit": return T("Clé", "Key")
        case "workspace": return "Workspace"
        default: return scope.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    static func intervalShort(_ interval: String?) -> String {
        switch (interval ?? "").lowercased() {
        case "daily": return T("jour", "day")
        case "weekly": return T("semaine", "week")
        case "monthly": return T("mois", "month")
        default: return T("période", "period")
        }
    }

    static func intervalAdjective(_ interval: String?) -> String {
        switch (interval ?? "").lowercased() {
        case "daily": return T("quotidien", "daily")
        case "weekly": return T("hebdomadaire", "weekly")
        case "monthly": return T("mensuel", "monthly")
        default: return T("global", "overall")
        }
    }

    static func budget(from dto: OpenRouterResponse.BudgetDTO) -> OpenRouterBudget? {
        guard let limit = dto.limit_usd, limit > 0, let remaining = dto.remaining_usd else { return nil }
        let spend = dto.spend_usd ?? max(0, limit - remaining)
        return OpenRouterBudget(
            scope: dto.scope ?? "workspace",
            interval: dto.reset_interval,
            limit: limit,
            spend: spend,
            remaining: remaining,
            resetsAt: Formatting.parseISO(dto.resets_at)
        )
    }

    static func accountCredit(from data: Data) -> (total: Double, usage: Double, remaining: Double)? {
        guard let root = try? JSONDecoder().decode(OpenRouterCreditsResponse.self, from: data),
              let total = root.data.total_credits,
              let usage = root.data.total_usage else { return nil }
        let cleanTotal = max(0, total)
        let cleanUsage = max(0, usage)
        return (cleanTotal, cleanUsage, cleanTotal - cleanUsage)
    }

    static func parse(_ data: Data, credits: Data? = nil, now: Date = Date()) throws -> ProviderReading {
        let root: OpenRouterResponse
        do {
            root = try JSONDecoder().decode(OpenRouterResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse OpenRouter illisible. Réessayez plus tard.", "Unreadable OpenRouter response. Try again later."))
        }
        let key = root.data

        let budgets: [OpenRouterBudget] = (key.budgets ?? []).compactMap { budget(from: $0) }

        var primary: OpenRouterBudget?
        if let effective = key.effective_budget.flatMap({ budget(from: $0) }) {
            primary = effective
        } else if let limit = key.limit, limit > 0, let remaining = key.limit_remaining {
            primary = OpenRouterBudget(
                scope: "key_limit",
                interval: key.limit_reset,
                limit: limit,
                spend: max(0, limit - remaining),
                remaining: remaining,
                resetsAt: nil
            )
        } else if let tightest = budgets.min(by: { $0.remainingPercent < $1.remainingPercent }) {
            primary = tightest
        }

        var allBudgets = budgets
        if let primary, !allBudgets.contains(where: { sameBudget($0, primary) }) {
            allBudgets.insert(primary, at: 0)
        }

        let intervalRank: [String: Int] = ["daily": 0, "weekly": 1, "monthly": 2]
        let scopeRank: [String: Int] = ["key_limit": 0, "workspace": 1]
        func rank(_ budget: OpenRouterBudget) -> (Int, Int) {
            (intervalRank[(budget.interval ?? "").lowercased()] ?? 3, scopeRank[budget.scope] ?? 2)
        }
        allBudgets.sort { a, b in
            if let p = primary {
                let ap = sameBudget(a, p), bp = sameBudget(b, p)
                if ap != bp { return ap }
            }
            return rank(a) < rank(b)
        }

        let meters: [Meter] = allBudgets.enumerated().map { index, budget in
            Meter(
                id: "or-budget-\(index)",
                label: "\(scopeLabel(budget.scope)) · \(intervalShort(budget.interval))",
                usedPercent: budget.usedPercent,
                remainingPercent: budget.remainingPercent,
                resetsAt: budget.resetsAt,
                limited: budget.remaining <= 0.005,
                detail: T("\(Formatting.usd(budget.spend)) utilisés sur \(Formatting.usd(budget.limit))", "\(Formatting.usd(budget.spend)) used of \(Formatting.usd(budget.limit))")
            )
        }

        let daily = key.usage_daily ?? 0
        let weekly = key.usage_weekly ?? 0
        let monthly = key.usage_monthly ?? 0
        let monthlyUsageText = T("Dépensé : \(Formatting.usd(daily)) aujourd'hui · \(Formatting.usd(weekly)) cette semaine · \(Formatting.usd(monthly)) ce mois", "Spent: \(Formatting.usd(daily)) today · \(Formatting.usd(weekly)) this week · \(Formatting.usd(monthly)) this month")

        if let credits, let account = accountCredit(from: credits) {
            let total = max(0, account.total)
            let usage = max(0, account.usage)
            let remaining = max(0, account.remaining)
            let usedPercent = Formatting.clampPercent(total > 0 ? usage / total * 100 : 0)
            let remainingPercent = total > 0 ? Formatting.clampPercent(remaining / total * 100) : 0
            let limited = total <= 0 || remaining <= 0.005
            let detail = T("\(Formatting.usd(usage)) utilisés sur \(Formatting.usd(total))",
                           "\(Formatting.usd(usage)) used of \(Formatting.usd(total))")
            let meter = Meter(
                id: "openrouter-credit",
                label: T("Crédit du compte", "Account credit"),
                usedPercent: usedPercent,
                remainingPercent: remainingPercent,
                resetsAt: nil,
                limited: limited,
                detail: detail
            )
            return ProviderReading(
                provider: .openRouter,
                updatedAt: now,
                plan: nil,
                primaryLabel: T("Crédit du compte", "Account credit"),
                usedPercent: usedPercent,
                remainingPercent: remainingPercent,
                limited: limited,
                headline: T("\(Formatting.usd(remaining)) restants sur \(Formatting.usd(total))",
                            "\(Formatting.usd(remaining)) remaining of \(Formatting.usd(total))"),
                meters: [meter],
                notes: [monthlyUsageText],
                error: nil
            )
        }

        if let primary {
            let plan: String
            if primary.scope == "key_limit" {
                plan = T("Plafond clé · \(intervalShort(primary.interval))", "Key limit · \(intervalShort(primary.interval))")
            } else {
                plan = "\(scopeLabel(primary.scope)) · \(intervalShort(primary.interval))"
            }
            let primaryLabel: String
            if primary.scope == "key_limit" {
                primaryLabel = T("Plafond \(intervalAdjective(primary.interval)) de la clé", "\(intervalAdjective(primary.interval).capitalized) key limit")
            } else {
                primaryLabel = T("Budget \(scopeLabel(primary.scope).lowercased()) \(intervalAdjective(primary.interval))", "\(scopeLabel(primary.scope)) budget \(intervalAdjective(primary.interval))")
            }
            return ProviderReading(
                provider: .openRouter,
                updatedAt: now,
                plan: plan,
                primaryLabel: primaryLabel,
                usedPercent: primary.usedPercent,
                remainingPercent: primary.remainingPercent,
                limited: primary.remaining <= 0.005,
                headline: T("\(Formatting.usd(max(0, primary.remaining))) restants sur \(Formatting.usd(primary.limit))", "\(Formatting.usd(max(0, primary.remaining))) remaining of \(Formatting.usd(primary.limit))"),
                meters: meters,
                notes: [monthlyUsageText],
                error: nil
            )
        }

        // No limit: show usage without a percentage rather than a fake remaining value.
        return ProviderReading(
            provider: .openRouter,
            updatedAt: now,
            plan: nil,
            primaryLabel: T("Aucun plafond de budget", "No budget limit"),
            usedPercent: nil,
            remainingPercent: nil,
            limited: false,
            headline: T("Aucun plafond de budget actif", "No active budget limit"),
            meters: meters,
            notes: [monthlyUsageText],
            error: nil
        )
    }

    static func sameBudget(_ a: OpenRouterBudget, _ b: OpenRouterBudget) -> Bool {
        a.scope == b.scope
            && (a.interval ?? "") == (b.interval ?? "")
            && abs(a.limit - b.limit) < 0.0001
            && abs(a.remaining - b.remaining) < 0.0001
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = credentials.openRouterKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw ProviderFailure.message(T("Ajoutez votre clé OpenRouter dans Comptes.", "Add your OpenRouter key in Accounts."))
        }
        guard let keyURL = URL(string: "https://openrouter.ai/api/v1/key"),
              let creditsURL = URL(string: "https://openrouter.ai/api/v1/credits") else {
            throw ProviderFailure.message(T("Adresse du service OpenRouter invalide.", "Invalid OpenRouter service address."))
        }
        let headers = ["Authorization": "Bearer \(key)"]
        let data = try await HTTPClient.getJSON(url: keyURL, headers: headers)
        let credits = try? await HTTPClient.getJSON(url: creditsURL, headers: headers)
        return try parse(data, credits: credits, now: Date())
    }
}

// MARK: - RouterPlus Pass

struct RouterPlusActivityResponse: Decodable {
    struct Row: Decodable {
        let attempts: Int64?
        let input_tokens: Int64?
        let cached_input_tokens: Int64?
        let output_tokens: Int64?
    }
    let data: [Row]?
}

enum RouterPlusProvider {
    static let modelID = "deepseek/deepseek-v4.1-flash-1214"

    static func parseActivity(_ data: Data,
                              config: AppConfig,
                              cycleStart: Date,
                              cycleEnd: Date,
                              now: Date = Date()) throws -> ProviderReading {
        let response: RouterPlusActivityResponse
        do {
            response = try JSONDecoder().decode(RouterPlusActivityResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse RouterPlus illisible. Réessayez plus tard.", "Unreadable RouterPlus response. Try again later."))
        }

        let rows = response.data ?? []
        var attempts: Int64 = 0
        var input: Int64 = 0
        var cached: Int64 = 0
        var output: Int64 = 0
        for row in rows {
            attempts += max(0, row.attempts ?? 0)
            input += max(0, row.input_tokens ?? 0)
            cached += max(0, row.cached_input_tokens ?? 0)
            output += max(0, row.output_tokens ?? 0)
        }

        let cost = Formatting.passCostUSD(inputTokens: input, cachedInputTokens: cached, outputTokens: output)
        let allowance = config.routerPlusPlan.allowanceUSD
        let usedPercent = Formatting.clampPercent(allowance > 0 ? cost / allowance * 100 : 0)
        let remainingUSD = max(0, allowance - cost)
        let remainingPercent = Formatting.clampPercent(allowance > 0 ? remainingUSD / allowance * 100 : 0)
        let limited = remainingUSD <= 0.000001

        let day = Formatting.ordinalDay(config.routerPlusCycleDay)
        let meter = Meter(
            id: "routerplus-pass",
            label: "Pass DeepSeek",
            usedPercent: usedPercent,
            remainingPercent: remainingPercent,
            resetsAt: cycleEnd,
            limited: limited,
            detail: T("\(Formatting.usd(cost)) utilisés sur \(Formatting.usd(allowance))", "\(Formatting.usd(cost)) used of \(Formatting.usd(allowance))")
        )

        var notes: [String] = [T("Estimation : tokens du cycle × tarif Pass.", "Estimate: cycle tokens × Pass rate.")]
        if attempts > 0 {
            notes.append(T("\(Formatting.integer(Double(attempts))) requêtes · \(Formatting.compactTokens(input)) entrées · \(Formatting.compactTokens(output)) sorties", "\(Formatting.integer(Double(attempts))) requests · \(Formatting.compactTokens(input)) input · \(Formatting.compactTokens(output)) output"))
        } else {
            notes.append(T("Aucune requête sur ce cycle.", "No requests in this cycle."))
        }

        return ProviderReading(
            provider: .routerPlus,
            updatedAt: now,
            plan: config.routerPlusPlan.label,
            primaryLabel: T("Cycle mensuel (depuis le \(day))", "Monthly cycle (since the \(day))"),
            usedPercent: usedPercent,
            remainingPercent: remainingPercent,
            limited: limited,
            headline: T("\(Formatting.usd(remainingUSD)) restants sur \(Formatting.usd(allowance))", "\(Formatting.usd(remainingUSD)) remaining of \(Formatting.usd(allowance))"),
            meters: [meter],
            notes: notes,
            error: nil
        )
    }

    static func fetch(credentials: Credentials, config: AppConfig) async throws -> ProviderReading {
        let managementKey = credentials.routerPlusManagementKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !managementKey.isEmpty else {
            throw ProviderFailure.message(T("Ajoutez votre clé de gestion RouterPlus dans Comptes.", "Add your RouterPlus management key in Accounts."))
        }

        let now = Date()
        let cycle = Formatting.passCycle(anchorDay: config.routerPlusCycleDay, now: now)
        var components = URLComponents(string: "https://api.routerplus.com/v1/activity")
        components?.queryItems = [
            URLQueryItem(name: "group_by", value: "day"),
            URLQueryItem(name: "model", value: modelID),
            URLQueryItem(name: "from", value: Formatting.isoDateString(cycle.start)),
            URLQueryItem(name: "to", value: Formatting.isoDateString(now))
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service RouterPlus invalide.", "Invalid RouterPlus service address."))
        }

        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(managementKey)"])
        var reading = try parseActivity(data, config: config, cycleStart: cycle.start, cycleEnd: cycle.end, now: now)

        let inferenceKey = credentials.routerPlusInferenceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !inferenceKey.isEmpty, let balance = try? await fetchBalance(inferenceKey: inferenceKey) {
            reading.notes.insert(T("Solde crédit : \(Formatting.usd(balance))", "Credit balance: \(Formatting.usd(balance))"), at: 1)
        }
        return reading
    }

    static func fetchBalance(inferenceKey: String) async throws -> Double? {
        guard let url = URL(string: "https://api.routerplus.com/v1/usage") else { return nil }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(inferenceKey)"])
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let value = object["balance_usd"] as? Double { return value }
        if let number = object["balance_usd"] as? NSNumber { return number.doubleValue }
        return nil
    }
}

// MARK: - Dispatch

enum ProviderFetcher {
    static func fetch(id: ProviderID, credentials: Credentials, config: AppConfig) async -> Result<ProviderReading, Error> {
        do {
            let reading: ProviderReading
            switch id {
            case .openCodeGo:
                reading = try await OpenCodeGoProvider.fetch(config: config)
            case .routerPlus:
                reading = try await RouterPlusProvider.fetch(credentials: credentials, config: config)
            case .openRouter:
                reading = try await OpenRouterProvider.fetch(credentials: credentials)
            case .grokUltra:
                reading = try await GrokProvider.fetch(config: config)
            case .zai:
                reading = try await ZaiProvider.fetch(credentials: credentials)
            case .minimax:
                reading = try await MiniMaxProvider.fetch(credentials: credentials)
            case .synthetic:
                reading = try await SyntheticProvider.fetch(credentials: credentials)
            case .elevenLabs:
                reading = try await ElevenLabsProvider.fetch(credentials: credentials)
            case .deepSeek:
                reading = try await DeepSeekProvider.fetch(credentials: credentials)
            case .moonshot:
                reading = try await MoonshotProvider.fetch(credentials: credentials)
            case .stability:
                reading = try await StabilityProvider.fetch(credentials: credentials)
            case .deepgram:
                reading = try await DeepgramProvider.fetch(credentials: credentials)
            case .anthropic:
                reading = try await AnthropicProvider.fetch(credentials: credentials)
            case .openAI:
                reading = try await OpenAIProvider.fetch(credentials: credentials)
            case .cursor:
                reading = try await CursorProvider.fetch(credentials: credentials)
            case .githubCopilot:
                reading = try await GitHubCopilotProvider.fetch(credentials: credentials)
            case .together:
                reading = try await TogetherProvider.fetch(credentials: credentials)
            case .fireworks:
                reading = try await FireworksProvider.fetch(credentials: credentials)
            case .vercel:
                reading = try await VercelProvider.fetch(credentials: credentials)
            case .claudeCode:
                reading = try await ClaudeCodeProvider.fetch(config: config)
            case .codex:
                reading = try await CodexProvider.fetch(config: config)
            case .gemini:
                reading = try await GeminiOAuthProvider.fetch()
            case .antigravity:
                reading = try await AntigravityProvider.fetch(config: config)
            case .copilotCLI:
                reading = try await CopilotCLIProvider.fetch(config: config)
            case .cursorCLI:
                reading = try await CursorCLIProvider.fetch(config: config)
            case .amp:
                reading = try await AmpProvider.fetch(config: config)
            case .kiro:
                reading = try await KiroProvider.fetch(config: config)
            }
            return .success(reading)
        } catch {
            return .failure(error)
        }
    }

    static func friendlyMessage(_ error: Error) -> String {
        let raw: String
        if let failure = error as? ProviderFailure {
            raw = failure.message
        } else {
            raw = error.localizedDescription
        }
        let singleLine = raw.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let redacted = SecretRedactor.redact(singleLine)
        return redacted.isEmpty ? T("Erreur inconnue.", "Unknown error.") : String(redacted.prefix(180))
    }
}
