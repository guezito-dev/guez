import Foundation

// MARK: - Flexible decoding helpers

struct FlexibleDouble: Decodable {
    let value: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let integer = try? container.decode(Int.self) {
            value = Double(integer)
        } else if let text = try? container.decode(String.self) {
            value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            value = nil
        }
    }
}

struct FlexibleString: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            value = text
        } else if let number = try? container.decode(Double.self) {
            value = String(number)
        } else if let integer = try? container.decode(Int.self) {
            value = String(integer)
        } else {
            value = nil
        }
    }
}

private func requireKey(_ credentials: Credentials, _ key: SecretKey, provider: String) throws -> String {
    let value = credentials.value(for: key).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else {
        throw ProviderFailure.message(T("Ajoutez votre clé \(provider) dans Comptes.", "Add your \(provider) key in Accounts."))
    }
    return value
}

private func parsePercent(_ raw: String?) -> Double? {
    guard let raw else { return nil }
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "%", with: "")
    return Double(cleaned)
}

private func mostConstrainedMeter(_ meters: [Meter]) -> Meter {
    let limited = meters.filter { $0.limited }
    let pool = limited.isEmpty ? meters : limited
    return pool.min(by: { $0.remainingPercent < $1.remainingPercent }) ?? meters[0]
}

private func quotaHeadline(_ meters: [Meter]) -> String {
    let limited = meters.filter { $0.limited }
    if limited.isEmpty { return T("Aucune limite atteinte", "No limit reached") }
    return T("Limité : ", "Limited: ") + limited.map { $0.label }.joined(separator: ", ")
}

private func quotaReading(provider: ProviderID,
                          plan: String?,
                          meters: [Meter],
                          now: Date,
                          notes: [String] = []) -> ProviderReading {
    let primary = mostConstrainedMeter(meters)
    let isLimited = meters.contains { $0.limited }
    return ProviderReading(
        provider: provider,
        updatedAt: now,
        plan: plan,
        primaryLabel: T("Fenêtre la plus contrainte", "Most constrained window"),
        usedPercent: primary.usedPercent,
        remainingPercent: primary.remainingPercent,
        limited: isLimited,
        headline: quotaHeadline(meters),
        meters: meters,
        notes: notes,
        error: nil
    )
}

private func spendReading(provider: ProviderID,
                          spent: Double,
                          now: Date,
                          notes: [String] = []) -> ProviderReading {
    let value = Formatting.usd(spent)
    return ProviderReading(
        provider: provider,
        updatedAt: now,
        plan: nil,
        primaryLabel: T("ce mois", "this month"),
        usedPercent: nil,
        remainingPercent: nil,
        limited: false,
        headline: T("Dépensé ce mois : \(value)", "Spent this month: \(value)"),
        meters: [],
        notes: notes,
        error: nil,
        primaryValue: value
    )
}

private func balanceReading(provider: ProviderID,
                            value: String,
                            limited: Bool,
                            now: Date,
                            notes: [String] = []) -> ProviderReading {
    ProviderReading(
        provider: provider,
        updatedAt: now,
        plan: nil,
        primaryLabel: T("solde", "balance"),
        usedPercent: nil,
        remainingPercent: nil,
        limited: limited,
        headline: T("Solde : \(value)", "Balance: \(value)"),
        meters: [],
        notes: notes,
        error: nil,
        primaryValue: value
    )
}

// MARK: - DeepSeek

struct DeepSeekBalanceResponse: Decodable {
    struct Info: Decodable {
        let currency: String?
        let total_balance: FlexibleString?
        let granted_balance: FlexibleString?
        let topped_up_balance: FlexibleString?
    }
    let is_available: Bool?
    let balance_infos: [Info]?
}

enum DeepSeekProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: DeepSeekBalanceResponse
        do {
            root = try JSONDecoder().decode(DeepSeekBalanceResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse DeepSeek illisible. Réessayez plus tard.", "Unreadable DeepSeek response. Try again later."))
        }
        let infos = root.balance_infos ?? []
        guard let info = infos.first(where: { ($0.currency ?? "").uppercased() == "USD" }) ?? infos.first else {
            throw ProviderFailure.message(T("Aucun solde DeepSeek trouvé.", "No DeepSeek balance found."))
        }
        let currency = (info.currency ?? "USD").uppercased()
        let total = Double(info.total_balance?.value ?? "") ?? 0
        let available = root.is_available ?? (total > 0)
        let value = Formatting.currency(total, code: currency)
        var notes: [String] = []
        if let granted = Double(info.granted_balance?.value ?? ""), granted > 0 {
            notes.append(T("Offert : \(Formatting.currency(granted, code: currency))", "Granted: \(Formatting.currency(granted, code: currency))"))
        }
        if let topped = Double(info.topped_up_balance?.value ?? ""), topped > 0 {
            notes.append(T("Rechargé : \(Formatting.currency(topped, code: currency))", "Topped up: \(Formatting.currency(topped, code: currency))"))
        }
        return balanceReading(provider: .deepSeek, value: value, limited: !available || total <= 0, now: now, notes: notes)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .deepSeek, provider: "DeepSeek")
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else {
            throw ProviderFailure.message(T("Adresse du service DeepSeek invalide.", "Invalid DeepSeek service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
        return try parse(data)
    }
}

// MARK: - Moonshot Kimi

struct MoonshotBalanceResponse: Decodable {
    struct DataDTO: Decodable {
        let available_balance: Double?
        let voucher_balance: Double?
        let cash_balance: Double?
    }
    let code: Int?
    let data: DataDTO?
    let status: Bool?
}

enum MoonshotProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: MoonshotBalanceResponse
        do {
            root = try JSONDecoder().decode(MoonshotBalanceResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Moonshot illisible. Réessayez plus tard.", "Unreadable Moonshot response. Try again later."))
        }
        if let code = root.code, code != 0 {
            throw ProviderFailure.message(T("Moonshot a refusé la requête (code \(code)).", "Moonshot refused the request (code \(code))."))
        }
        if root.status == false {
            throw ProviderFailure.message(T("Moonshot a refusé la clé.", "Moonshot rejected the key."))
        }
        let available = root.data?.available_balance ?? 0
        let value = Formatting.usd(available)
        var notes: [String] = []
        if let voucher = root.data?.voucher_balance {
            notes.append(T("Offert : \(Formatting.usd(voucher))", "Voucher: \(Formatting.usd(voucher))"))
        }
        if let cash = root.data?.cash_balance {
            notes.append(T("Espèces : \(Formatting.usd(cash))", "Cash: \(Formatting.usd(cash))"))
        }
        return balanceReading(provider: .moonshot, value: value, limited: available <= 0, now: now, notes: notes)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .moonshot, provider: "Moonshot")
        guard let url = URL(string: "https://api.moonshot.ai/v1/users/me/balance") else {
            throw ProviderFailure.message(T("Adresse du service Moonshot invalide.", "Invalid Moonshot service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
        return try parse(data)
    }
}

// MARK: - Anthropic Claude

struct AnthropicCostResponse: Decodable {
    struct Bucket: Decodable {
        struct Result: Decodable {
            let amount: FlexibleString?
            let currency: String?
        }
        let results: [Result]?
    }
    let data: [Bucket]?
    let has_more: Bool?
    let next_page: String?
}

enum AnthropicProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: AnthropicCostResponse
        do {
            root = try JSONDecoder().decode(AnthropicCostResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Anthropic illisible. Réessayez plus tard.", "Unreadable Anthropic response. Try again later."))
        }
        var cents = 0.0
        for bucket in root.data ?? [] {
            for result in bucket.results ?? [] {
                cents += Double(result.amount?.value ?? "") ?? 0
            }
        }
        let spent = cents / 100.0
        return spendReading(provider: .anthropic, spent: spent, now: now,
                            notes: [T("Rapport de coûts Anthropic (clé admin).", "Anthropic cost report (admin key).")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .anthropicAdmin, provider: "Anthropic")
        let now = Date()
        var components = URLComponents(string: "https://api.anthropic.com/v1/organizations/cost_report")
        components?.queryItems = [
            URLQueryItem(name: "starting_at", value: Formatting.isoDateTimeString(Formatting.startOfMonthUTC(now))),
            URLQueryItem(name: "bucket_width", value: "1d"),
            URLQueryItem(name: "limit", value: "31")
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service Anthropic invalide.", "Invalid Anthropic service address."))
        }
        do {
            let data = try await HTTPClient.getJSON(url: url, headers: [
                "x-api-key": key,
                "anthropic-version": "2023-06-01"
            ])
            return try parse(data, now: now)
        } catch {
            let data = try await HTTPClient.getJSON(url: url, headers: [
                "Authorization": "Bearer \(key)",
                "anthropic-version": "2023-06-01"
            ])
            return try parse(data, now: now)
        }
    }
}

// MARK: - OpenAI

struct OpenAICostResponse: Decodable {
    struct Bucket: Decodable {
        struct Result: Decodable {
            struct Amount: Decodable {
                let value: Double?
                let currency: String?
            }
            let amount: Amount?
        }
        let results: [Result]?
    }
    let data: [Bucket]?
    let has_more: Bool?
    let next_page: String?
}

enum OpenAIProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: OpenAICostResponse
        do {
            root = try JSONDecoder().decode(OpenAICostResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse OpenAI illisible. Réessayez plus tard.", "Unreadable OpenAI response. Try again later."))
        }
        var spent = 0.0
        for bucket in root.data ?? [] {
            for result in bucket.results ?? [] {
                spent += result.amount?.value ?? 0
            }
        }
        return spendReading(provider: .openAI, spent: spent, now: now,
                            notes: [T("Rapport de coûts OpenAI (clé admin).", "OpenAI costs report (admin key).")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .openAIAdmin, provider: "OpenAI")
        let now = Date()
        let start = Int(Formatting.startOfMonthUTC(now).timeIntervalSince1970)
        var components = URLComponents(string: "https://api.openai.com/v1/organization/costs")
        components?.queryItems = [
            URLQueryItem(name: "start_time", value: String(start)),
            URLQueryItem(name: "bucket_width", value: "1d"),
            URLQueryItem(name: "limit", value: "31")
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service OpenAI invalide.", "Invalid OpenAI service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
        return try parse(data, now: now)
    }
}

// MARK: - Z.ai GLM

struct ZaiQuotaResponse: Decodable {
    struct Limit: Decodable {
        let type: String?
        let unit: Int?
        let number: Int?
        let percentage: Double?
        let nextResetTime: Double?
    }
    struct DataDTO: Decodable {
        let limits: [Limit]?
        let level: String?
    }
    let code: Int?
    let success: Bool?
    let msg: String?
    let data: DataDTO?
}

enum ZaiProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: ZaiQuotaResponse
        do {
            root = try JSONDecoder().decode(ZaiQuotaResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Z.ai illisible. Réessayez plus tard.", "Unreadable Z.ai response. Try again later."))
        }
        let ok = root.success ?? (root.code == 200)
        if !ok {
            let detail = (root.msg ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            throw ProviderFailure.message(detail.isEmpty ? T("Z.ai a refusé la clé.", "Z.ai rejected the key.") : "Z.ai : \(detail)")
        }
        var meters: [Meter] = []
        for limit in root.data?.limits ?? [] {
            let type = (limit.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard type == "TOKENS_LIMIT" || type == "CREDIT_LIMIT" else { continue }
            let id: String
            let label: String
            switch limit.unit {
            case 3:
                id = "5h"
                label = T("Fenêtre 5 h", "5 h window")
            case 6:
                id = "week"
                label = T("Semaine", "Week")
            default:
                continue
            }
            let used = Formatting.clampPercent(limit.percentage ?? 0)
            let remaining = Formatting.clampPercent(100 - used)
            let resets = limit.nextResetTime.map { Date(timeIntervalSince1970: $0 / 1000.0) }
            meters.append(Meter(id: id, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: used >= 100, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune fenêtre Z.ai trouvée.", "No Z.ai quota window found."))
        }
        let level = root.data?.level?.trimmingCharacters(in: .whitespacesAndNewlines)
        return quotaReading(provider: .zai, plan: (level?.isEmpty ?? true) ? nil : level, meters: meters, now: now)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .zai, provider: "Z.ai")
        guard let url = URL(string: "https://api.z.ai/api/monitor/usage/quota/limit") else {
            throw ProviderFailure.message(T("Adresse du service Z.ai invalide.", "Invalid Z.ai service address."))
        }
        do {
            let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": key])
            return try parse(data)
        } catch {
            let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
            return try parse(data)
        }
    }
}

// MARK: - MiniMax

struct MiniMaxQuotaResponse: Decodable {
    struct Row: Decodable {
        let model_name: String?
        let current_interval_used_percent: FlexibleString?
        let current_interval_total_percent: FlexibleString?
        let current_interval_status: Int?
        let end_time: Double?
        let current_weekly_used_percent: FlexibleString?
        let current_weekly_total_percent: FlexibleString?
        let current_weekly_status: Int?
        let weekly_end_time: Double?
    }
    struct BaseResp: Decodable {
        let status_code: Int?
        let status_msg: String?
    }
    let model_remains: [Row]?
    let base_resp: BaseResp?
}

enum MiniMaxProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: MiniMaxQuotaResponse
        do {
            root = try JSONDecoder().decode(MiniMaxQuotaResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse MiniMax illisible. Réessayez plus tard.", "Unreadable MiniMax response. Try again later."))
        }
        if let code = root.base_resp?.status_code, code != 0 {
            let detail = (root.base_resp?.status_msg ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            throw ProviderFailure.message(detail.isEmpty ? T("MiniMax a refusé la clé (code \(code)).", "MiniMax rejected the key (code \(code)).") : "MiniMax : \(detail)")
        }
        let rows = root.model_remains ?? []
        guard let row = rows.first(where: { ($0.model_name ?? "").lowercased() == "general" }) ?? rows.first else {
            throw ProviderFailure.message(T("Aucune fenêtre MiniMax trouvée.", "No MiniMax quota window found."))
        }
        var meters: [Meter] = []

        func addWindow(id: String, label: String, usedRaw: String?, totalRaw: String?, status: Int?, end: Double?) {
            guard status != 3 else { return }
            let usedValue = parsePercent(usedRaw) ?? 0
            let totalValue = parsePercent(totalRaw) ?? 100
            let used = Formatting.clampPercent(totalValue > 0 ? usedValue / totalValue * 100 : usedValue)
            let remaining = Formatting.clampPercent(100 - used)
            let resets = end.map { Date(timeIntervalSince1970: $0 / 1000.0) }
            meters.append(Meter(id: id, label: label, usedPercent: used, remainingPercent: remaining,
                                resetsAt: resets, limited: status == 2 || used >= 100, detail: nil))
        }

        addWindow(id: "5h", label: T("Fenêtre 5 h", "5 h window"),
                  usedRaw: row.current_interval_used_percent?.value,
                  totalRaw: row.current_interval_total_percent?.value,
                  status: row.current_interval_status, end: row.end_time)
        addWindow(id: "week", label: T("Semaine", "Week"),
                  usedRaw: row.current_weekly_used_percent?.value,
                  totalRaw: row.current_weekly_total_percent?.value,
                  status: row.current_weekly_status, end: row.weekly_end_time)

        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune fenêtre MiniMax trouvée.", "No MiniMax quota window found."))
        }
        return quotaReading(provider: .minimax, plan: nil, meters: meters, now: now)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .minimax, provider: "MiniMax")
        let urls = [
            "https://api.minimax.io/backend/account/token_plan/remains_percent",
            "https://api.minimaxi.com/backend/account/token_plan/remains_percent"
        ]
        var lastError: Error = ProviderFailure.message(T("Adresse du service MiniMax invalide.", "Invalid MiniMax service address."))
        for raw in urls {
            guard let url = URL(string: raw) else { continue }
            do {
                let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
                return try parse(data)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}

// MARK: - Synthetic

struct SyntheticQuotaResponse: Decodable {
    struct PlanWeekly: Decodable {
        let nextRegenAt: String?
        let percentRemaining: Double?
        let nextRegenPercent: Double?
    }
    struct Rolling: Decodable {
        let remaining: Double?
        let max: Double?
        let nextTickAt: String?
        let limited: Bool?
    }
    struct WeeklyToken: Decodable {
        let nextRegenAt: String?
        let percentRemaining: Double?
        let maxCredits: FlexibleDouble?
        let remainingCredits: FlexibleDouble?
    }
    struct Subscription: Decodable {
        let limit: Double?
        let requests: Double?
        let renewsAt: String?
    }
    struct Search: Decodable {
        struct Hourly: Decodable {
            let limit: Double?
            let requests: Double?
            let renewsAt: String?
        }
        let hourly: Hourly?
    }
    let planWeeklyLimit: PlanWeekly?
    let rollingFiveHourLimit: Rolling?
    let weeklyTokenLimit: WeeklyToken?
    let subscription: Subscription?
    let search: Search?
}

enum SyntheticProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: SyntheticQuotaResponse
        do {
            root = try JSONDecoder().decode(SyntheticQuotaResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Synthetic illisible. Réessayez plus tard.", "Unreadable Synthetic response. Try again later."))
        }
        var meters: [Meter] = []
        if let plan = root.planWeeklyLimit, let remaining = plan.percentRemaining {
            let remainingPct = Formatting.clampPercent(remaining)
            meters.append(Meter(id: "week", label: T("Semaine", "Week"),
                                usedPercent: Formatting.clampPercent(100 - remainingPct),
                                remainingPercent: remainingPct,
                                resetsAt: Formatting.parseISO(plan.nextRegenAt),
                                limited: remainingPct <= 0, detail: nil))
        } else if let weekly = root.weeklyTokenLimit, let remaining = weekly.percentRemaining {
            let remainingPct = Formatting.clampPercent(remaining)
            meters.append(Meter(id: "week", label: T("Semaine", "Week"),
                                usedPercent: Formatting.clampPercent(100 - remainingPct),
                                remainingPercent: remainingPct,
                                resetsAt: Formatting.parseISO(weekly.nextRegenAt),
                                limited: remainingPct <= 0, detail: nil))
        } else if let sub = root.subscription, let limit = sub.limit, limit > 0 {
            let used = Formatting.clampPercent((sub.requests ?? 0) / limit * 100)
            let remainingPct = Formatting.clampPercent(100 - used)
            meters.append(Meter(id: "week", label: T("Semaine", "Week"),
                                usedPercent: used, remainingPercent: remainingPct,
                                resetsAt: Formatting.parseISO(sub.renewsAt),
                                limited: remainingPct <= 0, detail: nil))
        }
        if let rolling = root.rollingFiveHourLimit, let max = rolling.max, max > 0, let remaining = rolling.remaining {
            let remainingPct = Formatting.clampPercent(remaining / max * 100)
            meters.append(Meter(id: "5h", label: T("Fenêtre 5 h", "5 h window"),
                                usedPercent: Formatting.clampPercent(100 - remainingPct),
                                remainingPercent: remainingPct,
                                resetsAt: Formatting.parseISO(rolling.nextTickAt),
                                limited: rolling.limited == true || remainingPct <= 0, detail: nil))
        }
        guard !meters.isEmpty else {
            throw ProviderFailure.message(T("Aucune fenêtre Synthetic trouvée.", "No Synthetic quota window found."))
        }
        var notes: [String] = []
        if let hourly = root.search?.hourly, let limit = hourly.limit, limit > 0 {
            notes.append(T("Recherche : \(Formatting.integer(hourly.requests ?? 0)) / \(Formatting.integer(limit)) cette heure",
                           "Search: \(Formatting.integer(hourly.requests ?? 0)) / \(Formatting.integer(limit)) this hour"))
        }
        return quotaReading(provider: .synthetic, plan: nil, meters: meters, now: now, notes: notes)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .synthetic, provider: "Synthetic")
        guard let url = URL(string: "https://api.synthetic.new/v2/quotas") else {
            throw ProviderFailure.message(T("Adresse du service Synthetic invalide.", "Invalid Synthetic service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
        return try parse(data)
    }
}

// MARK: - ElevenLabs

struct ElevenLabsSubscriptionResponse: Decodable {
    struct Overage: Decodable {
        let amount: String?
        let currency: String?
    }
    let tier: String?
    let character_count: Double?
    let character_limit: Double?
    let next_character_count_reset_unix: Double?
    let status: String?
    let current_overage: Overage?
}

enum ElevenLabsProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: ElevenLabsSubscriptionResponse
        do {
            root = try JSONDecoder().decode(ElevenLabsSubscriptionResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse ElevenLabs illisible. Réessayez plus tard.", "Unreadable ElevenLabs response. Try again later."))
        }
        let limit = root.character_limit ?? 0
        guard limit > 0 else {
            throw ProviderFailure.message(T("Aucun quota de caractères ElevenLabs trouvé.", "No ElevenLabs character quota found."))
        }
        let usedCount = root.character_count ?? 0
        let used = Formatting.clampPercent(usedCount / limit * 100)
        let remaining = Formatting.clampPercent(100 - used)
        let resets = root.next_character_count_reset_unix.map { Date(timeIntervalSince1970: $0) }
        let meter = Meter(
            id: "characters",
            label: T("Caractères", "Characters"),
            usedPercent: used,
            remainingPercent: remaining,
            resetsAt: resets,
            limited: root.status == "free_disabled" || remaining <= 0,
            detail: "\(Formatting.integer(usedCount)) / \(Formatting.integer(limit))"
        )
        let remainingCount = max(0, limit - usedCount)
        var notes: [String] = []
        if let amount = root.current_overage?.amount, let value = Double(amount), value > 0 {
            let currency = root.current_overage?.currency ?? "usd"
            notes.append(T("Dépassement : \(Formatting.currency(value, code: currency))", "Overage: \(Formatting.currency(value, code: currency))"))
        }
        let primary = mostConstrainedMeter([meter])
        return ProviderReading(
            provider: .elevenLabs,
            updatedAt: now,
            plan: root.tier,
            primaryLabel: T("Caractères", "Characters"),
            usedPercent: primary.usedPercent,
            remainingPercent: primary.remainingPercent,
            limited: primary.limited,
            headline: T("\(Formatting.integer(remainingCount)) restants sur \(Formatting.integer(limit)) caractères",
                        "\(Formatting.integer(remainingCount)) remaining of \(Formatting.integer(limit)) characters"),
            meters: [meter],
            notes: notes,
            error: nil
        )
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .elevenLabs, provider: "ElevenLabs")
        guard let url = URL(string: "https://api.elevenlabs.io/v1/user/subscription") else {
            throw ProviderFailure.message(T("Adresse du service ElevenLabs invalide.", "Invalid ElevenLabs service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["xi-api-key": key])
        return try parse(data)
    }
}

// MARK: - Cursor

struct CursorUsageResponse: Decodable {
    struct Event: Decodable {
        struct TokenUsage: Decodable {
            let totalCents: FlexibleDouble?
        }
        let chargedCents: FlexibleDouble?
        let requestsCosts: FlexibleDouble?
        let tokenUsage: TokenUsage?
    }
    struct Pagination: Decodable {
        let numPages: Int?
        let currentPage: Int?
        let hasNextPage: Bool?
    }
    let totalUsageEventsCount: Int?
    let usageEvents: [Event]?
    let pagination: Pagination?
}

enum CursorProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: CursorUsageResponse
        do {
            root = try JSONDecoder().decode(CursorUsageResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Cursor illisible. Réessayez plus tard.", "Unreadable Cursor response. Try again later."))
        }
        var cents = 0.0
        let events = root.usageEvents ?? []
        for event in events {
            cents += event.chargedCents?.value ?? event.tokenUsage?.totalCents?.value ?? 0
        }
        let spent = cents / 100.0
        let count = root.totalUsageEventsCount ?? events.count
        return spendReading(provider: .cursor, spent: spent, now: now,
                            notes: [T("\(Formatting.integer(Double(count))) événements · API admin Cursor",
                                      "\(Formatting.integer(Double(count))) events · Cursor admin API")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .cursor, provider: "Cursor")
        guard let url = URL(string: "https://api.cursor.com/teams/filtered-usage-events") else {
            throw ProviderFailure.message(T("Adresse du service Cursor invalide.", "Invalid Cursor service address."))
        }
        let now = Date()
        let startMs = Int64(Formatting.startOfMonthUTC(now).timeIntervalSince1970 * 1000)
        let endMs = Int64(now.timeIntervalSince1970 * 1000)
        let auth = "Basic " + Data((key + ":").utf8).base64EncodedString()
        let headers = ["Authorization": auth, "Content-Type": "application/json"]
        var totalCents = 0.0
        var totalCount = 0
        var page = 1
        var maxPages = 1
        repeat {
            let body: [String: Any] = [
                "startDate": startMs,
                "endDate": endMs,
                "page": page,
                "pageSize": 1000
            ]
            let payload = try JSONSerialization.data(withJSONObject: body)
            let data = try await HTTPClient.postJSON(url: url, headers: headers, body: payload)
            let root: CursorUsageResponse
            do {
                root = try JSONDecoder().decode(CursorUsageResponse.self, from: data)
            } catch {
                throw ProviderFailure.message(T("Réponse Cursor illisible. Réessayez plus tard.", "Unreadable Cursor response. Try again later."))
            }
            let events = root.usageEvents ?? []
            for event in events {
                totalCents += event.chargedCents?.value ?? event.tokenUsage?.totalCents?.value ?? 0
            }
            totalCount += events.count
            maxPages = min(10, max(1, root.pagination?.numPages ?? 1))
            let hasNext = root.pagination?.hasNextPage ?? (page < maxPages)
            if !hasNext { break }
            page += 1
        } while page <= maxPages
        let spent = totalCents / 100.0
        return spendReading(provider: .cursor, spent: spent, now: now,
                            notes: [T("\(Formatting.integer(Double(totalCount))) événements · API admin Cursor",
                                      "\(Formatting.integer(Double(totalCount))) events · Cursor admin API")])
    }
}

// MARK: - GitHub Copilot

struct GitHubUserResponse: Decodable {
    let login: String?
}

struct GitHubAIUsageResponse: Decodable {
    struct Item: Decodable {
        let product: String?
        let sku: String?
        let model: String?
        let unitType: String?
        let grossQuantity: Double?
        let grossAmount: Double?
        let discountAmount: Double?
        let netQuantity: Double?
        let netAmount: Double?
    }
    let user: String?
    let usageItems: [Item]?
}

enum GitHubCopilotProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: GitHubAIUsageResponse
        do {
            root = try JSONDecoder().decode(GitHubAIUsageResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse GitHub illisible. Réessayez plus tard.", "Unreadable GitHub response. Try again later."))
        }
        var spent = 0.0
        var credits = 0.0
        for item in root.usageItems ?? [] {
            spent += item.netAmount ?? 0
            credits += item.netQuantity ?? 0
        }
        return spendReading(provider: .githubCopilot, spent: spent, now: now,
                            notes: [T("\(Formatting.integer(credits)) crédits IA ce mois",
                                      "\(Formatting.integer(credits)) AI credits this month")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .githubToken, provider: "GitHub")
        let headers = [
            "Authorization": "Bearer \(key)",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2026-03-10"
        ]
        guard let userURL = URL(string: "https://api.github.com/user") else {
            throw ProviderFailure.message(T("Adresse du service GitHub invalide.", "Invalid GitHub service address."))
        }
        let userData = try await HTTPClient.getJSON(url: userURL, headers: headers)
        let login = (try? JSONDecoder().decode(GitHubUserResponse.self, from: userData))?.login ?? ""
        guard !login.isEmpty else {
            throw ProviderFailure.message(T("Impossible de lire le compte GitHub.", "Could not read the GitHub account."))
        }
        let now = Date()
        let calendar = Formatting.utcCalendar
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        var components = URLComponents(string: "https://api.github.com/users/\(login)/settings/billing/ai_credit/usage")
        components?.queryItems = [
            URLQueryItem(name: "year", value: String(year)),
            URLQueryItem(name: "month", value: String(month))
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service GitHub invalide.", "Invalid GitHub service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: headers)
        return try parse(data, now: now)
    }
}

// MARK: - Together AI

struct TogetherBillingResponse: Decodable {
    struct Window: Decodable {
        struct Item: Decodable {
            let type: String?
            let product_name: String?
            let cost: FlexibleString?
        }
        let date: String?
        let line_items: [Item]?
    }
    let data: [Window]?
    let next_cursor: String?
    let currency: String?
}

enum TogetherProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: TogetherBillingResponse
        do {
            root = try JSONDecoder().decode(TogetherBillingResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Together illisible. Réessayez plus tard.", "Unreadable Together response. Try again later."))
        }
        var spent = 0.0
        for window in root.data ?? [] {
            for item in window.line_items ?? [] {
                spent += Double(item.cost?.value ?? "") ?? 0
            }
        }
        return spendReading(provider: .together, spent: spent, now: now,
                            notes: [T("Facturation organisation Together (jusqu'à hier)",
                                      "Together org billing (through yesterday)")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .together, provider: "Together")
        let now = Date()
        let month = Formatting.monthKeyUTC(now)
        var total = 0.0
        var cursor: String?
        var pages = 0
        repeat {
            var components = URLComponents(string: "https://api.together.ai/v1/org/billing/usage")
            var items = [
                URLQueryItem(name: "month", value: month),
                URLQueryItem(name: "granularity", value: "day"),
                URLQueryItem(name: "limit", value: "100")
            ]
            if let cursor { items.append(URLQueryItem(name: "after", value: cursor)) }
            components?.queryItems = items
            guard let url = components?.url else {
                throw ProviderFailure.message(T("Adresse du service Together invalide.", "Invalid Together service address."))
            }
            let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
            let root: TogetherBillingResponse
            do {
                root = try JSONDecoder().decode(TogetherBillingResponse.self, from: data)
            } catch {
                throw ProviderFailure.message(T("Réponse Together illisible. Réessayez plus tard.", "Unreadable Together response. Try again later."))
            }
            for window in root.data ?? [] {
                for item in window.line_items ?? [] {
                    total += Double(item.cost?.value ?? "") ?? 0
                }
            }
            cursor = root.next_cursor
            pages += 1
        } while cursor != nil && pages < 10
        return spendReading(provider: .together, spent: total, now: now,
                            notes: [T("Facturation organisation Together (jusqu'à hier)",
                                      "Together org billing (through yesterday)")])
    }
}

// MARK: - Fireworks AI

struct FireworksAccountsResponse: Decodable {
    struct Account: Decodable {
        let name: String?
        let displayName: String?
    }
    let accounts: [Account]?
}

struct FireworksBillingResponse: Decodable {
    struct Money: Decodable {
        let currencyCode: String?
        let units: FlexibleString?
        let nanos: Double?
    }
    struct LineItem: Decodable {
        let totalCost: Money?
    }
    let lineItems: [LineItem]?
}

enum FireworksProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: FireworksBillingResponse
        do {
            root = try JSONDecoder().decode(FireworksBillingResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Fireworks illisible. Réessayez plus tard.", "Unreadable Fireworks response. Try again later."))
        }
        var spent = 0.0
        for item in root.lineItems ?? [] {
            let units = Double(item.totalCost?.units?.value ?? "0") ?? 0
            let nanos = item.totalCost?.nanos ?? 0
            spent += units + nanos / 1_000_000_000.0
        }
        return spendReading(provider: .fireworks, spent: spent, now: now,
                            notes: [T("Facturation compte Fireworks", "Fireworks account billing")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .fireworks, provider: "Fireworks")
        let headers = ["Authorization": "Bearer \(key)"]
        guard let accountsURL = URL(string: "https://api.fireworks.ai/v1/accounts?readMask=name,displayName") else {
            throw ProviderFailure.message(T("Adresse du service Fireworks invalide.", "Invalid Fireworks service address."))
        }
        let accountsData = try await HTTPClient.getJSON(url: accountsURL, headers: headers)
        let accounts = (try? JSONDecoder().decode(FireworksAccountsResponse.self, from: accountsData))?.accounts ?? []
        guard let name = accounts.first?.name, let accountID = name.split(separator: "/").last.map(String.init), !accountID.isEmpty else {
            throw ProviderFailure.message(T("Aucun compte Fireworks trouvé.", "No Fireworks account found."))
        }
        let now = Date()
        var components = URLComponents(string: "https://api.fireworks.ai/v1/accounts/\(accountID)/billing/summary")
        components?.queryItems = [
            URLQueryItem(name: "startTime", value: Formatting.isoDateTimeString(Formatting.startOfMonthUTC(now))),
            URLQueryItem(name: "endTime", value: Formatting.isoDateTimeString(Formatting.startOfNextMonthUTC(now)))
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service Fireworks invalide.", "Invalid Fireworks service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: headers)
        return try parse(data, now: now)
    }
}

// MARK: - Stability AI

struct StabilityBalanceResponse: Decodable {
    let credits: Double?
}

enum StabilityProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        let root: StabilityBalanceResponse
        do {
            root = try JSONDecoder().decode(StabilityBalanceResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Stability illisible. Réessayez plus tard.", "Unreadable Stability response. Try again later."))
        }
        let credits = root.credits ?? 0
        let value = Formatting.decimal(credits, digits: 2)
        let approximate = Formatting.usd(credits * 0.01)
        return ProviderReading(
            provider: .stability,
            updatedAt: now,
            plan: nil,
            primaryLabel: T("crédits", "credits"),
            usedPercent: nil,
            remainingPercent: nil,
            limited: credits <= 0,
            headline: "≈ \(approximate)",
            meters: [],
            notes: [T("1 crédit = 0,01 $", "1 credit = $0.01")],
            error: nil,
            primaryValue: value
        )
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .stability, provider: "Stability")
        guard let url = URL(string: "https://api.stability.ai/v1/user/balance") else {
            throw ProviderFailure.message(T("Adresse du service Stability invalide.", "Invalid Stability service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: ["Authorization": "Bearer \(key)"])
        return try parse(data)
    }
}

// MARK: - Deepgram

struct DeepgramProjectsResponse: Decodable {
    struct Project: Decodable {
        let project_id: String?
        let name: String?
    }
    let projects: [Project]?
}

struct DeepgramBalancesResponse: Decodable {
    struct Balance: Decodable {
        let amount: Double?
        let units: String?
    }
    let balances: [Balance]?
}

enum DeepgramProvider {
    static func parse(_ data: Data, now: Date = Date(), projectName: String? = nil) throws -> ProviderReading {
        let root: DeepgramBalancesResponse
        do {
            root = try JSONDecoder().decode(DeepgramBalancesResponse.self, from: data)
        } catch {
            throw ProviderFailure.message(T("Réponse Deepgram illisible. Réessayez plus tard.", "Unreadable Deepgram response. Try again later."))
        }
        let total = (root.balances ?? []).reduce(0.0) { $0 + ($1.amount ?? 0) }
        let value = Formatting.usd(total)
        var notes: [String] = []
        if let projectName, !projectName.isEmpty {
            notes.append(T("Projet : \(projectName)", "Project: \(projectName)"))
        }
        return balanceReading(provider: .deepgram, value: value, limited: total <= 0, now: now, notes: notes)
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .deepgram, provider: "Deepgram")
        let headers = ["Authorization": "Token \(key)"]
        guard let projectsURL = URL(string: "https://api.deepgram.com/v1/projects") else {
            throw ProviderFailure.message(T("Adresse du service Deepgram invalide.", "Invalid Deepgram service address."))
        }
        let projectsData = try await HTTPClient.getJSON(url: projectsURL, headers: headers)
        let projects = (try? JSONDecoder().decode(DeepgramProjectsResponse.self, from: projectsData))?.projects ?? []
        guard let project = projects.first, let id = project.project_id, !id.isEmpty else {
            throw ProviderFailure.message(T("Aucun projet Deepgram trouvé.", "No Deepgram project found."))
        }
        guard let balancesURL = URL(string: "https://api.deepgram.com/v1/projects/\(id)/balances") else {
            throw ProviderFailure.message(T("Adresse du service Deepgram invalide.", "Invalid Deepgram service address."))
        }
        let data = try await HTTPClient.getJSON(url: balancesURL, headers: headers)
        return try parse(data, projectName: project.name)
    }
}

// MARK: - Vercel

struct VercelTeamsResponse: Decodable {
    struct Team: Decodable {
        let id: String?
        let slug: String?
        let name: String?
    }
    let teams: [Team]?
}

enum VercelProvider {
    static func parse(_ data: Data, now: Date = Date()) throws -> ProviderReading {
        var spent = 0.0
        let text = String(data: data, encoding: .utf8) ?? ""
        for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)) as? [String: Any] else { continue }
            if let value = object["BilledCost"] as? Double {
                spent += value
            } else if let value = object["BilledCost"] as? String, let number = Double(value) {
                spent += number
            } else if let number = object["BilledCost"] as? NSNumber {
                spent += number.doubleValue
            }
        }
        return spendReading(provider: .vercel, spent: spent, now: now,
                            notes: [T("Facturation équipe Vercel (FOCUS)", "Vercel team billing (FOCUS)")])
    }

    static func fetch(credentials: Credentials) async throws -> ProviderReading {
        let key = try requireKey(credentials, .vercel, provider: "Vercel")
        let headers = ["Authorization": "Bearer \(key)"]
        guard let teamsURL = URL(string: "https://api.vercel.com/v2/teams?limit=20") else {
            throw ProviderFailure.message(T("Adresse du service Vercel invalide.", "Invalid Vercel service address."))
        }
        let teamsData = try await HTTPClient.getJSON(url: teamsURL, headers: headers)
        let teams = (try? JSONDecoder().decode(VercelTeamsResponse.self, from: teamsData))?.teams ?? []
        guard let teamID = teams.first?.id, !teamID.isEmpty else {
            throw ProviderFailure.message(T("Aucune équipe Vercel trouvée.", "No Vercel team found."))
        }
        let now = Date()
        var components = URLComponents(string: "https://api.vercel.com/v1/billing/charges")
        components?.queryItems = [
            URLQueryItem(name: "teamId", value: teamID),
            URLQueryItem(name: "from", value: Formatting.isoDateTimeString(Formatting.startOfMonthUTC(now))),
            URLQueryItem(name: "to", value: Formatting.isoDateTimeString(now))
        ]
        guard let url = components?.url else {
            throw ProviderFailure.message(T("Adresse du service Vercel invalide.", "Invalid Vercel service address."))
        }
        let data = try await HTTPClient.getJSON(url: url, headers: [
            "Authorization": "Bearer \(key)",
            "Accept": "application/jsonl"
        ])
        return try parse(data, now: now)
    }
}
