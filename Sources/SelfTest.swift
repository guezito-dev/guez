import Foundation
import AppKit

enum SelfTest {
    private final class Checker {
        var passed = 0
        var failed = 0
        var total = 0
        var failures: [String] = []

        func check(_ condition: Bool, _ label: String) {
            total += 1
            if condition {
                passed += 1
            } else {
                failed += 1
                failures.append(label)
            }
        }

        func equal<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
            total += 1
            if actual == expected {
                passed += 1
            } else {
                failed += 1
                failures.append("\(label) : attendu \(expected), obtenu \(actual)")
            }
        }

        func close(_ actual: Double, _ expected: Double, tolerance: Double = 0.0001, _ label: String) {
            close(actual, expected, label, tolerance: tolerance)
        }

        func close(_ actual: Double, _ expected: Double, _ tolerance: Double, _ label: String) {
            total += 1
            if abs(actual - expected) <= tolerance {
                passed += 1
            } else {
                failed += 1
                failures.append("\(label) : attendu \(expected), obtenu \(actual)")
            }
        }

        func close(_ actual: Double, _ expected: Double, _ label: String, tolerance: Double = 0.0001) {
            close(actual, expected, tolerance, label)
        }
    }

    private static func seg(_ provider: ProviderID?, _ text: String, _ level: HealthLevel) -> BarSegment {
        BarSegment(provider: provider, text: text, level: level)
    }

    private static func reading(provider: ProviderID,
                                remaining: Double?,
                                used: Double? = nil,
                                limited: Bool = false) -> ProviderReading {
        let usedValue = used ?? (remaining.map { 100 - $0 })
        return ProviderReading(
            provider: provider,
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            plan: nil,
            primaryLabel: "Test",
            usedPercent: usedValue,
            remainingPercent: remaining,
            limited: limited,
            headline: "Test",
            meters: [],
            notes: [],
            error: nil
        )
    }

    @MainActor
    static func run() -> (ok: Bool, passed: Int, total: Int) {
        let c = Checker()
        L10n.shared.set(.fr)
        var config = AppConfig.default

        // MARK: Health thresholds
        c.equal(HealthRules.level(remainingPercent: 80, limited: false, config: config), .ok, "80 % reste sain")
        c.equal(HealthRules.level(remainingPercent: 36, limited: false, config: config), .ok, "36 % reste sain")
        c.equal(HealthRules.level(remainingPercent: 35, limited: false, config: config), .warning, "35 % en alerte")
        c.equal(HealthRules.level(remainingPercent: 16, limited: false, config: config), .warning, "16 % en alerte")
        c.equal(HealthRules.level(remainingPercent: 15, limited: false, config: config), .critical, "15 % critique")
        c.equal(HealthRules.level(remainingPercent: 0, limited: false, config: config), .critical, "0 % critique")
        c.equal(HealthRules.level(remainingPercent: 80, limited: true, config: config), .critical, "limité toujours critique")
        c.equal(HealthRules.level(remainingPercent: nil, limited: false, config: config), .unknown, "sans donnée inconnu")

        var customConfig = config
        customConfig.warningThreshold = 50
        customConfig.criticalThreshold = 20
        c.equal(HealthRules.level(remainingPercent: 45, limited: false, config: customConfig), .warning, "seuil d'alerte personnalisé")
        c.equal(HealthRules.level(remainingPercent: 25, limited: false, config: customConfig), .warning, "seuil critique personnalisé borne haute")
        c.equal(HealthRules.level(remainingPercent: 20, limited: false, config: customConfig), .critical, "seuil critique personnalisé")

        // MARK: Bar, remaining mode
        var readings: [ProviderID: ProviderReading] = [
            .openCodeGo: reading(provider: .openCodeGo, remaining: 0, used: 100, limited: true),
            .routerPlus: reading(provider: .routerPlus, remaining: 92.917),
            .openRouter: reading(provider: .openRouter, remaining: 76.2),
            .grokUltra: reading(provider: .grokUltra, remaining: 97.518)
        ]
        let segments = BarBuilder.segments(config: config, readings: readings)
        c.equal(segments.count, 4, "quatre segments")
        c.equal(segments.map { $0.text }, ["0%", "93%", "76%", "98%"], "textes de la barre")
        c.equal(segments.map { $0.provider }, [.openCodeGo, .routerPlus, .openRouter, .grokUltra], "icônes de la barre")
        c.equal(segments.map { $0.level }, [.critical, .ok, .ok, .ok], "couleurs de la barre")
        c.equal(BarBuilder.plainText(segments, separator: .dot), "GO 0%  ·  RP 93%  ·  OR 76%  ·  GK 98%", "texte brut point médian")
        c.equal(BarBuilder.plainText(segments, separator: .pipe), "GO 0%  |  RP 93%  |  OR 76%  |  GK 98%", "texte brut barre")

        // MARK: Bar, used mode (color still follows remaining)
        config.displayMode = .used
        let usedSegments = BarBuilder.segments(config: config, readings: readings)
        c.equal(usedSegments.map { $0.text }, ["100%", "7%", "24%", "2%"], "textes en mode utilisé")
        c.equal(usedSegments.map { $0.level }, [.critical, .ok, .ok, .ok], "couleurs en mode utilisé")
        config.displayMode = .remaining

        // MARK: Filter
        config.filterEnabled = true
        config.filterMaxRemaining = 25
        let filtered = BarBuilder.segments(config: config, readings: readings)
        c.equal(filtered, [seg(.openCodeGo, "0%", .critical)], "filtre sous 25 % ne garde que GO")
        c.equal(BarBuilder.accessibilityLabel(config: config, readings: readings, segments: filtered),
                "guez : OpenCode Go : 0 % restant", "libellé accessibilité filtré")

        var healthy: [ProviderID: ProviderReading] = [
            .openCodeGo: reading(provider: .openCodeGo, remaining: 80),
            .routerPlus: reading(provider: .routerPlus, remaining: 92),
            .openRouter: reading(provider: .openRouter, remaining: 76),
            .grokUltra: reading(provider: .grokUltra, remaining: 97)
        ]
        let allOk = BarBuilder.segments(config: config, readings: healthy)
        c.equal(allOk, [seg(nil, "Tout OK", .ok)], "filtre actif, tout au-dessus : Tout OK")

        healthy[.grokUltra] = ProviderReading.failed(.grokUltra, error: "Erreur réseau")
        let withError = BarBuilder.segments(config: config, readings: healthy)
        c.equal(withError, [seg(.grokUltra, "?", .unknown)], "erreur affichée avec ? par défaut")
        config.showErrorInBar = false
        let hiddenError = BarBuilder.segments(config: config, readings: healthy)
        c.equal(hiddenError, [seg(nil, "Tout OK", .ok)], "erreur masquée quand l'option est coupée")
        config.showErrorInBar = true

        var grokOnly = config
        grokOnly.providers = grokOnly.providers.map { var p = $0; p.enabled = (p.id == .grokUltra); return p }
        let unknownOnly = BarBuilder.segments(config: grokOnly, readings: [.grokUltra: ProviderReading.failed(.grokUltra, error: "x")])
        c.equal(unknownOnly, [seg(.grokUltra, "?", .unknown)], "aucune donnée : ?")

        config.filterEnabled = false
        let errorUnfiltered = BarBuilder.segments(config: config, readings: [.grokUltra: ProviderReading.failed(.grokUltra, error: "x")])
        c.equal(errorUnfiltered.count, 4, "sans filtre, chaque fournisseur est présent")
        c.equal(errorUnfiltered.last, seg(.grokUltra, "?", .unknown), "dernier fournisseur en erreur")

        readings[.openRouter] = reading(provider: .openRouter, remaining: nil, used: nil)
        let noLimit = BarBuilder.segments(config: config, readings: readings)
        c.equal(noLimit.first(where: { $0.provider == .openRouter }), seg(.openRouter, "--", .unknown), "sans plafond : tirets")

        // MARK: Badges and edge cases
        c.equal(BarBuilder.sanitizedBadge("  GROKEXTRA ", fallback: "GK"), "GROK", "sigle tronqué à 4 caractères")
        c.equal(BarBuilder.sanitizedBadge("   ", fallback: "GK"), "GK", "sigle vide remplacé")
        c.equal(BarBuilder.sanitizedBadge("GO", fallback: "X"), "GO", "sigle court conservé")

        var noProviders = AppConfig.default
        noProviders.providers = noProviders.providers.map { var p = $0; p.enabled = false; return p }
        c.equal(BarBuilder.segments(config: noProviders, readings: readings), [seg(nil, "Fournisseurs", .unknown)], "aucun fournisseur activé")
        c.equal(BarBuilder.segments(config: config, readings: [:]), [seg(nil, "…", .unknown)], "aucune lecture")

        var reordered = AppConfig.default
        reordered.providers = [
            ProviderConfig(id: .grokUltra, enabled: true, badge: "GROK"),
            ProviderConfig(id: .openRouter, enabled: true, badge: "OR"),
            ProviderConfig(id: .routerPlus, enabled: true, badge: "RP"),
            ProviderConfig(id: .openCodeGo, enabled: false, badge: "GO")
        ]
        let reorderedSegments = BarBuilder.segments(config: reordered, readings: readings)
        c.equal(reorderedSegments.map { $0.text }, ["98%", "--", "93%"], "ordre personnalisé et forfait désactivé")
        c.equal(reorderedSegments.map { $0.provider }, [.grokUltra, .openRouter, .routerPlus], "icônes dans l'ordre personnalisé")

        // MARK: Config normalization
        var messy = AppConfig.default
        messy.providers = [ProviderConfig(id: .openRouter, enabled: true, badge: "  OPENROUTER  ")]
        messy.warningThreshold = 10
        messy.criticalThreshold = 40
        messy.filterMaxRemaining = 500
        messy.refreshMinutes = 0
        messy.routerPlusCycleDay = 31
        messy.okColorHex = "bleu"
        let clean = messy.normalized()
        c.equal(clean.providers.count, ProviderID.allCases.count, "fournisseurs manquants rajoutés")
        c.equal(clean.providers.first?.id, .openRouter, "ordre existant conservé")
        c.equal(clean.providers.first?.badge, "OPEN", "sigle normalisé")
        c.equal(clean.warningThreshold, 10, "alerte bornée")
        c.equal(clean.criticalThreshold, 9, "critique borné sous l'alerte")
        c.equal(clean.refreshMinutes, 1, "intervalle minimal")
        c.equal(clean.routerPlusCycleDay, 28, "jour d'ancrage borné")
        c.equal(clean.filterMaxRemaining, 95, "filtre borné")
        c.equal(clean.okColorHex, AppConfig.defaultOKColor, "couleur invalide remplacée")
        c.equal(AppConfig.validHex("#a1b2c3", fallback: "#000000"), "#A1B2C3", "couleur hexadécimale normalisée")

        var legacyColors = AppConfig.default
        legacyColors.okColorHex = "#2EB85C"
        legacyColors.warningColorHex = "#F5A623"
        legacyColors.criticalColorHex = "#F05252"
        let migrated = legacyColors.normalized()
        c.equal(migrated.okColorHex, "#00E5C3", "ancien vert migré vers turquoise néon")
        c.equal(migrated.warningColorHex, "#FFD60A", "ancien ambre migré vers jaune signal")
        c.equal(migrated.criticalColorHex, "#FF2E88", "ancien rouge migré vers magenta néon")
        var v11Colors = AppConfig.default
        v11Colors.okColorHex = "#5ECF8E"
        v11Colors.warningColorHex = "#E8B04A"
        v11Colors.criticalColorHex = "#F07167"
        let migrated11 = v11Colors.normalized()
        c.equal(migrated11.okColorHex, "#00E5C3", "ancien vert guez 1.1 migré vers turquoise néon")
        c.equal(migrated11.warningColorHex, "#FFD60A", "ancien ambre guez 1.1 migré vers jaune signal")
        c.equal(migrated11.criticalColorHex, "#FF2E88", "ancien corail guez 1.1 migré vers magenta néon")
        var migrated12 = AppConfig.default
        migrated12.okColorHex = "#8FAFC4"
        migrated12.warningColorHex = "#D4A373"
        migrated12.criticalColorHex = "#E2664B"
        let migrated12Clean = migrated12.normalized()
        c.equal(migrated12Clean.okColorHex, "#00E5C3", "ancienne palette pastel guez 1.2 migrée vers turquoise néon")
        c.equal(migrated12Clean.warningColorHex, "#FFD60A", "ancienne palette pastel guez 1.2 migrée vers jaune signal")
        c.equal(migrated12Clean.criticalColorHex, "#FF2E88", "ancienne palette pastel guez 1.2 migrée vers magenta néon")
        var customColors = AppConfig.default
        customColors.okColorHex = "#3B82F6"
        c.equal(customColors.normalized().okColorHex, "#3B82F6", "couleur personnalisée conservée")

        // MARK: RouterPlus cycle
        let cycleBefore = Formatting.passCycle(anchorDay: 27, now: Formatting.parseISO("2026-12-26T10:00:00Z")!)
        c.equal(Formatting.isoDateString(cycleBefore.start), "2026-11-27", "cycle avant l'ancre : début")
        c.equal(Formatting.isoDateString(cycleBefore.end), "2026-12-27", "cycle avant l'ancre : fin")
        let cycleOn = Formatting.passCycle(anchorDay: 27, now: Formatting.parseISO("2026-12-27T00:00:00Z")!)
        c.equal(Formatting.isoDateString(cycleOn.start), "2026-12-27", "cycle le jour de l'ancre : début")
        c.equal(Formatting.isoDateString(cycleOn.end), "2027-01-27", "cycle le jour de l'ancre : fin")
        let cycleYear = Formatting.passCycle(anchorDay: 27, now: Formatting.parseISO("2027-01-10T12:00:00Z")!)
        c.equal(Formatting.isoDateString(cycleYear.start), "2026-12-27", "cycle à cheval sur l'année : début")
        c.equal(Formatting.isoDateString(cycleYear.end), "2027-01-27", "cycle à cheval sur l'année : fin")
        let cycleFirst = Formatting.passCycle(anchorDay: 1, now: Formatting.parseISO("2027-01-01T05:00:00Z")!)
        c.equal(Formatting.isoDateString(cycleFirst.start), "2027-01-01", "cycle ancré au 1er : début")
        c.equal(Formatting.isoDateString(cycleFirst.end), "2027-02-01", "cycle ancré au 1er : fin")

        // MARK: RouterPlus Pass cost
        c.close(Formatting.passCostUSD(inputTokens: 426_741_730, cachedInputTokens: 414_247_808, outputTokens: 2_183_254),
                8.853568248, 1e-9, "coût Pass sur les tokens réels du jour")
        c.close(Formatting.passCostUSD(inputTokens: 0, cachedInputTokens: 0, outputTokens: 0), 0, 1e-12, "coût nul")
        c.close(Formatting.passCostUSD(inputTokens: 1_000_000, cachedInputTokens: 0, outputTokens: 0), 0.30, 1e-9, "prix entrée par million")
        c.close(Formatting.passCostUSD(inputTokens: 1_000_000, cachedInputTokens: 1_000_000, outputTokens: 0), 0.006, 1e-9, "prix entrée cachée par million")
        c.close(Formatting.passCostUSD(inputTokens: 1_000_000, cachedInputTokens: 0, outputTokens: 1_000_000), 1.50, 1e-9, "prix entrée + sortie")
        c.close(Formatting.passCostUSD(inputTokens: 100, cachedInputTokens: 500, outputTokens: 0), 0.0000006, 1e-12, "cachés bornés aux entrées")

        // MARK: OpenCode Go
        let goJSON = """
        {"data":{"workspace":{"id":"org_x"},"go":{"rolling":{"percent":0,"limited":false,"resetsAt":1798426016457},"weekly":{"percent":100,"limited":true,"resetsAt":1798416000000},"monthly":{"percent":52,"limited":false,"resetsAt":1800462431000}},"budgets":[]}}
        """.data(using: .utf8)!
        let goReading = try! OpenCodeGoProvider.parse(goJSON, config: AppConfig.default, now: Date(timeIntervalSince1970: 1_800_000_000))
        c.equal(goReading.meters.count, 3, "OpenCode : trois fenêtres")
        c.equal(goReading.limited, true, "OpenCode : limité si une fenêtre l'est")
        c.equal(goReading.remainingPercent, 0, "OpenCode : la plus contrainte est la semaine à 100 %")
        c.equal(goReading.meters.map { $0.label }, ["Fenêtre 5 h", "Semaine", "Mois"], "OpenCode : libellés")
        c.equal(goReading.meters[2].remainingPercent, 48, "OpenCode : mois à 52 % utilisé = 48 % restant")
        c.equal(goReading.headline, "Limité : Semaine", "OpenCode : résumé limité")

        var goMonthly = AppConfig.default
        goMonthly.goWindow = .monthly
        let goMonthlyReading = try! OpenCodeGoProvider.parse(goJSON, config: goMonthly, now: Date())
        c.equal(goMonthlyReading.primaryLabel, "Mois", "OpenCode : fenêtre mensuelle choisie")
        c.equal(goMonthlyReading.remainingPercent, 48, "OpenCode : reste mensuel")
        c.equal(goMonthlyReading.limited, true, "OpenCode : limité global signalé même sur une autre fenêtre")

        var goRolling = AppConfig.default
        goRolling.goWindow = .rolling
        let goRollingReading = try! OpenCodeGoProvider.parse(goJSON, config: goRolling, now: Date())
        c.equal(goRollingReading.remainingPercent, 100, "OpenCode : fenêtre 5 h à 0 % utilisé")

        var goWeekly = AppConfig.default
        goWeekly.goWindow = .weekly
        let goWeeklyReading = try! OpenCodeGoProvider.parse(goJSON, config: goWeekly, now: Date())
        c.equal(goWeeklyReading.primaryLabel, "Semaine", "OpenCode : fenêtre semaine choisie")
        c.equal(goWeeklyReading.remainingPercent, 0, "OpenCode : reste hebdomadaire")

        let goHealthy = """
        {"data":{"go":{"rolling":{"percent":10,"limited":false,"resetsAt":1798426016457},"weekly":{"percent":20,"limited":false,"resetsAt":1798416000000},"monthly":{"percent":30,"limited":false,"resetsAt":1800462431000}}}}
        """.data(using: .utf8)!
        let goHealthyReading = try! OpenCodeGoProvider.parse(goHealthy, config: AppConfig.default, now: Date())
        c.equal(goHealthyReading.limited, false, "OpenCode : non limité")
        c.equal(goHealthyReading.remainingPercent, 70, "OpenCode : la plus contrainte non limitée est le mois")
        c.equal(goHealthyReading.headline, "Aucune limite atteinte", "OpenCode : résumé sain")

        var goThrow = false
        do { _ = try OpenCodeGoProvider.parse("{\"data\":{}}".data(using: .utf8)!, config: AppConfig.default) } catch { goThrow = true }
        c.check(goThrow, "OpenCode : absence de forfait Go lève une erreur")
        var goBadThrow = false
        do { _ = try OpenCodeGoProvider.parse("pas du json".data(using: .utf8)!, config: AppConfig.default) } catch { goBadThrow = true }
        c.check(goBadThrow, "OpenCode : JSON illisible lève une erreur")

        // MARK: OpenRouter
        let orJSON = """
        {"data":{"label":"sk-or-v1-…","limit":20,"limit_remaining":15.236476625,"limit_reset":"monthly","usage":4.763523375,"usage_daily":0.381360357,"usage_weekly":4.363232755,"usage_monthly":4.763523375,"budgets":[{"scope":"workspace","limit_usd":80,"spend_usd":4.7635,"remaining_usd":75.2365,"reset_interval":"monthly"},{"scope":"workspace","limit_usd":40,"spend_usd":4.7635,"remaining_usd":35.2365,"reset_interval":"weekly"},{"scope":"workspace","limit_usd":20,"spend_usd":4.7635,"remaining_usd":15.2365,"reset_interval":"daily"}],"effective_budget":{"scope":"key_limit","limit_usd":20,"spend_usd":4.763523625,"remaining_usd":15.236476375,"reset_interval":"monthly"}}}
        """.data(using: .utf8)!
        let orReading = try! OpenRouterProvider.parse(orJSON, now: Date(timeIntervalSince1970: 1_800_000_000))
        c.equal(orReading.remainingPercent, 15.236476375 / 20 * 100, "OpenRouter : reste du budget effectif")
        c.equal(orReading.limited, false, "OpenRouter : non limité")
        c.equal(orReading.plan, "Plafond clé · mois", "OpenRouter : formule")
        c.equal(orReading.primaryLabel, "Plafond mensuel de la clé", "OpenRouter : libellé principal")
        c.equal(orReading.meters.count, 4, "OpenRouter : budget effectif plus les trois budgets")
        c.equal(orReading.meters.first?.label, "Clé · mois", "OpenRouter : budget effectif en tête")
        c.check(orReading.meters.first?.limited == false, "OpenRouter : budget effectif non limité")
        c.check(orReading.headline?.contains("$15,24 restants sur $20,00") == true, "OpenRouter : résumé en dollars")
        c.check(orReading.notes.first?.contains("$0,38 aujourd'hui") == true, "OpenRouter : dépense du jour")
        c.check(orReading.notes.first?.contains("$4,76 ce mois") == true, "OpenRouter : dépense du mois")

        let orKeyOnly = """
        {"data":{"limit":10,"limit_remaining":2.5,"limit_reset":"monthly","usage":7.5}}
        """.data(using: .utf8)!
        let orKeyReading = try! OpenRouterProvider.parse(orKeyOnly, now: Date())
        c.equal(orKeyReading.remainingPercent, 25, "OpenRouter : limite de clé seule")
        c.equal(orKeyReading.meters.count, 1, "OpenRouter : un seul plafond clé")
        c.equal(orKeyReading.meters[0].limited, false, "OpenRouter : clé à 25 % non limitée")

        let orLimited = """
        {"data":{"limit":10,"limit_remaining":0,"limit_reset":"monthly","usage":10}}
        """.data(using: .utf8)!
        let orLimitedReading = try! OpenRouterProvider.parse(orLimited, now: Date())
        c.equal(orLimitedReading.limited, true, "OpenRouter : plafond atteint")
        c.equal(orLimitedReading.remainingPercent, 0, "OpenRouter : reste nul")

        let orNone = """
        {"data":{"usage":1.25,"usage_daily":0.1,"usage_weekly":0.5,"usage_monthly":1.25}}
        """.data(using: .utf8)!
        let orNoneReading = try! OpenRouterProvider.parse(orNone, now: Date())
        c.equal(orNoneReading.remainingPercent, nil, "OpenRouter : aucun plafond, pas de faux reste")
        c.equal(orNoneReading.primaryLabel, "Aucun plafond de budget", "OpenRouter : libellé sans plafond")
        c.equal(orNoneReading.meters.count, 0, "OpenRouter : aucune jauge sans plafond")

        let orCredits = """
        {"data":{"total_credits":28.24,"total_usage":4.79}}
        """.data(using: .utf8)!
        let orAccountReading = try! OpenRouterProvider.parse(orJSON, credits: orCredits, now: Date(timeIntervalSince1970: 1_800_000_000))
        c.equal(orAccountReading.primaryValue, nil, "OpenRouter : pas de montant en valeur principale")
        c.equal(orAccountReading.primaryLabel, "Crédit du compte", "OpenRouter : libellé crédit du compte")
        c.check(abs((orAccountReading.usedPercent ?? -1) - (4.79 / 28.24 * 100)) < 0.0001, "OpenRouter : pourcentage utilisé du crédit du compte")
        c.check(abs((orAccountReading.remainingPercent ?? -1) - ((28.24 - 4.79) / 28.24 * 100)) < 0.0001, "OpenRouter : pourcentage restant du crédit du compte")
        c.equal(orAccountReading.headline, "$23,45 restants sur $28,24", "OpenRouter : résumé du crédit du compte")
        c.equal(orAccountReading.meters.count, 1, "OpenRouter : une jauge de crédit du compte")
        c.equal(orAccountReading.meters.first?.label, "Crédit du compte", "OpenRouter : libellé de la jauge de crédit")
        c.equal(orAccountReading.meters.first?.detail, "$4,79 utilisés sur $28,24", "OpenRouter : détail de la jauge de crédit")
        c.equal(orAccountReading.limited, false, "OpenRouter : crédit du compte non épuisé")
        c.check(orAccountReading.notes.first?.contains("$4,76 ce mois") == true, "OpenRouter : dépense du mois conservée")

        let orCreditsEmpty = """
        {"data":{"total_credits":10,"total_usage":12}}
        """.data(using: .utf8)!
        let orEmptyAccountReading = try! OpenRouterProvider.parse(orJSON, credits: orCreditsEmpty, now: Date())
        c.equal(orEmptyAccountReading.usedPercent, 100, "OpenRouter : crédit épuisé utilisé plafonné à 100 %")
        c.equal(orEmptyAccountReading.remainingPercent, 0, "OpenRouter : crédit épuisé restant à 0 %")
        c.equal(orEmptyAccountReading.headline, "$0,00 restants sur $10,00", "OpenRouter : crédit du compte épuisé affiché à zéro")
        c.equal(orEmptyAccountReading.limited, true, "OpenRouter : crédit du compte épuisé marqué limité")
        let orBadCredits = "pas du json".data(using: .utf8)!
        let orFallbackReading = try! OpenRouterProvider.parse(orJSON, credits: orBadCredits, now: Date())
        c.equal(orFallbackReading.primaryLabel, "Plafond mensuel de la clé", "OpenRouter : repli sur le plafond clé si crédits illisibles")

        // MARK: RouterPlus
        let rpJSON = """
        {"data":[{"date":"2026-12-27","attempts":2,"input_tokens":426741730,"cached_input_tokens":414247808,"output_tokens":2183254}],"group_by":"day"}
        """.data(using: .utf8)!
        let cycle = Formatting.passCycle(anchorDay: 27, now: Formatting.parseISO("2026-12-27T23:00:00Z")!)
        var rpPassConfig = AppConfig.default
        rpPassConfig.routerPlusPlan = .pass
        let rpReading = try! RouterPlusProvider.parseActivity(rpJSON, config: rpPassConfig, cycleStart: cycle.start, cycleEnd: cycle.end, now: Date())
        c.close(rpReading.usedPercent ?? -1, 8.853568248 / 125 * 100, 1e-9, "RouterPlus : pourcentage utilisé sur 125 $")
        c.close(rpReading.remainingPercent ?? -1, (125 - 8.853568248) / 125 * 100, 1e-9, "RouterPlus : pourcentage restant")
        c.close(rpReading.usedPercent ?? -1, 7.0828545984, 1e-9, "RouterPlus : 7,08 % utilisé")
        c.equal(rpReading.limited, false, "RouterPlus : non limité")
        c.equal(rpReading.plan, "Pass", "RouterPlus : formule Pass")
        c.equal(rpReading.meters.count, 1, "RouterPlus : une jauge")
        c.equal(rpReading.meters[0].resetsAt, cycle.end, "RouterPlus : reset à la fin du cycle")
        c.check(rpReading.meters[0].detail?.contains("$8,85 utilisés sur $125,00") == true, "RouterPlus : détail en dollars")
        c.check(rpReading.notes.contains(where: { $0.contains("2 requêtes") }), "RouterPlus : nombre de requêtes")
        c.check(rpReading.notes.contains(where: { $0.contains("Estimation") }), "RouterPlus : mention estimation")

        let rpPlusReading = try! RouterPlusProvider.parseActivity(rpJSON, config: AppConfig.default, cycleStart: cycle.start, cycleEnd: cycle.end, now: Date())
        c.close(rpPlusReading.usedPercent ?? -1, 8.853568248 / 260 * 100, 1e-9, "RouterPlus : formule Pass Plus par défaut sur 260 $")
        c.equal(rpPlusReading.plan, "Pass Plus", "RouterPlus : libellé Pass Plus par défaut")
        c.check(rpPlusReading.meters[0].detail?.contains("$8,85 utilisés sur $260,00") == true, "RouterPlus : détail Pass Plus")
        c.check(rpPlusReading.headline?.contains("$251,15 restants sur $260,00") == true, "RouterPlus : reste Pass Plus")

        var rpMaxConfig = AppConfig.default
        rpMaxConfig.routerPlusPlan = .max
        let rpMaxReading = try! RouterPlusProvider.parseActivity(rpJSON, config: rpMaxConfig, cycleStart: cycle.start, cycleEnd: cycle.end, now: Date())
        c.close(rpMaxReading.usedPercent ?? -1, 8.853568248 / 1500 * 100, 1e-9, "RouterPlus : formule Pass Max sur 1 500 $")
        c.equal(rpMaxReading.plan, "Pass Max", "RouterPlus : libellé Pass Max")

        let rpEmpty = try! RouterPlusProvider.parseActivity("{\"data\":[]}".data(using: .utf8)!, config: AppConfig.default, cycleStart: cycle.start, cycleEnd: cycle.end, now: Date())
        c.equal(rpEmpty.usedPercent, 0, "RouterPlus : cycle vide à 0 %")
        c.equal(rpEmpty.remainingPercent, 100, "RouterPlus : cycle vide à 100 % restant")
        c.check(rpEmpty.notes.contains(where: { $0.contains("Aucune requête") }), "RouterPlus : mention cycle vide")

        var rpOverThrow = false
        do { _ = try RouterPlusProvider.parseActivity("[]".data(using: .utf8)!, config: AppConfig.default, cycleStart: cycle.start, cycleEnd: cycle.end) } catch { rpOverThrow = true }
        c.check(rpOverThrow, "RouterPlus : réponse inattendue lève une erreur")

        let rpOverJSON = """
        {"data":[{"input_tokens":1000000000,"cached_input_tokens":0,"output_tokens":0}]}
        """.data(using: .utf8)!
        let rpOver = try! RouterPlusProvider.parseActivity(rpOverJSON, config: AppConfig.default, cycleStart: cycle.start, cycleEnd: cycle.end, now: Date())
        c.equal(rpOver.limited, true, "RouterPlus : dépassement de l'allocation")
        c.equal(rpOver.remainingPercent, 0, "RouterPlus : reste plancher à 0")
        c.equal(rpOver.usedPercent, 100, "RouterPlus : utilisé plafonné à 100")

        // MARK: Grok
        let grokJSON = """
        {"status":"ok","plan":"Ultra","period":"weekly","usedPercent":2.482,"resetsAt":"2027-01-02T13:19:00Z","payAsYouGo":{"mode":"unlimited","usedCents":0},"partialFailure":null}
        """.data(using: .utf8)!
        let grokReading = try! GrokProvider.parse(grokJSON, now: Date(timeIntervalSince1970: 1_800_000_000))
        c.equal(grokReading.plan, "Ultra", "Grok : formule Ultra")
        c.equal(grokReading.primaryLabel, "Pool hebdomadaire", "Grok : libellé hebdomadaire")
        c.close(grokReading.remainingPercent ?? -1, 97.518, 1e-9, "Grok : reste")
        c.equal(grokReading.limited, false, "Grok : non limité")
        c.equal(grokReading.meters.count, 1, "Grok : une jauge")
        c.equal(grokReading.meters[0].resetsAt, Formatting.parseISO("2027-01-02T13:19:00Z"), "Grok : date de reset")
        c.equal(grokReading.notes.count, 0, "Grok : pas de note")

        let grokFull = """
        {"status":"ok","plan":"Ultra","period":"weekly","usedPercent":100,"resetsAt":"2027-01-02T13:19:00Z"}
        """.data(using: .utf8)!
        let grokFullReading = try! GrokProvider.parse(grokFull, now: Date())
        c.equal(grokFullReading.limited, true, "Grok : 100 % utilisé = limité")
        c.equal(grokFullReading.remainingPercent, 0, "Grok : reste nul")

        var grokThrow = false
        do { _ = try GrokProvider.parse("{\"status\":\"error\"}".data(using: .utf8)!) } catch { grokThrow = true }
        c.check(grokThrow, "Grok : statut non ok lève une erreur")
        var grokMissing = false
        do { _ = try GrokProvider.parse("{\"status\":\"ok\",\"plan\":\"Ultra\"}".data(using: .utf8)!) } catch { grokMissing = true }
        c.check(grokMissing, "Grok : usedPercent absent lève une erreur")

        // MARK: Formatting
        c.equal(Formatting.barPercent(92.917), "93%", "pourcentage compact")
        c.equal(Formatting.barPercent(-4), "0%", "pourcentage compact borné bas")
        c.equal(Formatting.barPercent(140), "100%", "pourcentage compact borné haut")
        c.equal(Formatting.intPercent(92.917), "93 %", "pourcentage lisible")
        c.equal(Formatting.decimalPercent(2.482), "2,5 %", "pourcentage décimal français")
        c.equal(Formatting.usd(15.236476625), "$15,24", "dollars à la française")
        let bigUSD = Formatting.usd(1500).replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
        c.equal(bigUSD, "$1 500,00", "séparateur de milliers")
        c.equal(Formatting.compactTokens(426_741_730), "426,7 M", "tokens en millions")
        c.equal(Formatting.compactTokens(1_500_000_000), "1,5 Md", "tokens en milliards")
        c.equal(Formatting.compactTokens(1_500), "1,5 k", "tokens en milliers")
        c.equal(Formatting.compactTokens(999), "999", "tokens bruts")
        c.equal(Formatting.ordinalDay(1), "1er", "ordinal 1er")
        c.equal(Formatting.ordinalDay(27), "27", "ordinal 27")

        // MARK: Dates
        let base = Formatting.parseISO("2026-12-27T12:00:00Z")!
        c.equal(Formatting.resetRelative(base.addingTimeInterval(2 * 86400 + 3 * 3600 + 60), now: base), "dans 2 j 3 h", "reset relatif jours")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(5 * 3600), now: base), "dans 5 h", "reset relatif heures")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(5400), now: base), "dans 1 h 30 min", "reset relatif heures et minutes")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(1800), now: base), "dans 30 min", "reset relatif minutes")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(20), now: base), "dans moins d'une minute", "reset relatif imminent")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(-60), now: base), "maintenant", "reset passé")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(86400), now: base), "dans 1 j", "reset relatif un jour")
        c.check(Formatting.parseISO("2026-12-27T13:19:00.500Z") != nil, "ISO avec fraction de seconde")
        c.equal(Formatting.parseISO("2026-12-27"), Formatter.isoDay.date(from: "2026-12-27"), "date simple AAAA-MM-JJ")
        c.equal(Formatting.isoDateString(cycle.start), "2026-12-27", "date ISO UTC")

        // MARK: Applying errors to cached data
        var existing = reading(provider: .grokUltra, remaining: 80)
        existing.error = "Erreur réseau"
        c.equal(existing.hasData, true, "erreur sur donnée en cache : donnée conservée")
        c.equal(existing.remainingPercent, 80, "reste conservé malgré l'erreur")
        c.equal(existing.clearedError().error, nil, "erreur effacée avant écriture du cache")

        // MARK: Fonts, icons and bar title
        FontRegistrar.registerBundledFonts()
        c.check(NSFont(name: "Rubik-ExtraBold", size: 12) != nil, "police Rubik ExtraBold enregistrée")
        c.check(NSFont(name: "Rubik-Regular", size: 12) != nil, "police Rubik Regular enregistrée")
        c.check(NSFont(name: "Unbounded-SemiBold", size: 12) != nil, "police Unbounded SemiBold enregistrée")
        for id in ProviderID.allCases {
            if id.isOriginal {
                c.check(ProviderIconLoader.templateImage(for: id) != nil, "icône présente pour \(id.rawValue)")
                c.check(ProviderIconLoader.tintedImage(for: id, color: GuezPalette.nsCoral, size: 15) != nil, "icône teintée pour \(id.rawValue)")
            } else {
                c.check(!id.symbolName.isEmpty, "symbole présent pour \(id.rawValue)")
            }
        }
        c.equal(AppConfig.defaultOKColor, "#00E5C3", "turquoise néon sain guez")
        c.equal(AppConfig.defaultWarningColor, "#FFD60A", "jaune signal alerte guez")
        c.equal(AppConfig.defaultCriticalColor, "#FF2E88", "magenta néon critique guez")

        let titleSnapshot = MenuBarSnapshot(
            segments: segments,
            separator: .dot,
            okColorHex: AppConfig.defaultOKColor,
            warningColorHex: AppConfig.defaultWarningColor,
            criticalColorHex: AppConfig.defaultCriticalColor,
            accessibilityLabel: "guez",
            tooltip: "guez"
        )
        let title = BarTitleRenderer.attributedTitle(snapshot: titleSnapshot)
        var attachmentCount = 0
        title.enumerateAttribute(.attachment, in: NSRange(location: 0, length: title.length)) { value, _, _ in
            if value != nil { attachmentCount += 1 }
        }
        c.equal(attachmentCount, 4, "quatre icônes dans le titre de la barre")
        var rubikFound = false
        title.enumerateAttribute(.font, in: NSRange(location: 0, length: title.length)) { value, _, _ in
            if let font = value as? NSFont, font.fontName == "Rubik-ExtraBold" { rubikFound = true }
        }
        c.check(rubikFound, "texte de la barre en Rubik ExtraBold")
        c.check(title.string.contains("0%") && title.string.contains("93%"), "pourcentages présents dans le titre")
        c.check(!title.string.contains("GO") && !title.string.contains("RP"), "sigles absents du titre de la barre")

        // MARK: Bar tooltip
        let tipReadings: [ProviderID: ProviderReading] = [
            .openCodeGo: reading(provider: .openCodeGo, remaining: 0, used: 100, limited: true),
            .routerPlus: reading(provider: .routerPlus, remaining: 92.917),
            .openRouter: reading(provider: .openRouter, remaining: 76.2),
            .grokUltra: reading(provider: .grokUltra, remaining: 97.518)
        ]
        let tipConfig = AppConfig.default
        let tipSegments = BarBuilder.segments(config: tipConfig, readings: tipReadings)
        let tip = BarBuilder.tooltip(config: tipConfig, readings: tipReadings, segments: tipSegments,
                                     updatedAt: Formatting.parseISO("2026-12-28T00:35:00Z"))
        let tipLines = tip.components(separatedBy: "\n")
        c.equal(tipLines.count, 5, "infobulle : en-tête plus une ligne par forfait")
        c.check(tipLines[0].hasPrefix("guez · "), "infobulle : en-tête avec heure")
        c.equal(tipLines[1], "OpenCode Go : 0 % restant · limité", "infobulle : OpenCode Go limité")
        c.equal(tipLines[2], "RouterPlus Pass : 93 % restant", "infobulle : RouterPlus")
        c.equal(tipLines[3], "OpenRouter : 76 % restant", "infobulle : OpenRouter")
        c.equal(tipLines[4], "Grok Ultra : 98 % restant", "infobulle : Grok")
        c.check(!tip.contains(", "), "infobulle : pas de liste à rallonge sur une ligne")

        var tipFiltered = tipConfig
        tipFiltered.filterEnabled = true
        tipFiltered.filterMaxRemaining = 25
        let tipHealthy: [ProviderID: ProviderReading] = [
            .openCodeGo: reading(provider: .openCodeGo, remaining: 80),
            .routerPlus: reading(provider: .routerPlus, remaining: 92),
            .openRouter: reading(provider: .openRouter, remaining: 76),
            .grokUltra: reading(provider: .grokUltra, remaining: 97)
        ]
        let okSegments = BarBuilder.segments(config: tipFiltered, readings: tipHealthy)
        let okTip = BarBuilder.tooltip(config: tipFiltered, readings: tipHealthy, segments: okSegments)
        c.equal(okTip, "guez\nTout est au-dessus du seuil", "infobulle : repli Tout OK")

        // MARK: Compact bar, mark and font size
        c.equal(BarTitleRenderer.fontSize, 13.5, "taille de police de la barre augmentée")
        c.equal(BarTitleRenderer.baseFont().fontName, "Rubik-ExtraBold", "barre en Rubik ExtraBold")
        c.equal(CompactBarMode.always.resolved(for: nil), true, "barre compacte toujours")
        c.equal(CompactBarMode.never.resolved(for: nil), false, "barre compacte jamais")
        c.equal(CompactBarMode.auto.resolved(for: nil), false, "barre compacte auto sans écran")
        c.equal(AppConfig.default.resolvedCompactBar, .auto, "barre compacte auto par défaut")
        var compactConfig = AppConfig.default
        compactConfig.compactBar = nil
        c.equal(compactConfig.normalized().resolvedCompactBar, .auto, "ancien config sans compactBar migré en auto")
        compactConfig.compactBar = .always
        c.equal(compactConfig.normalized().resolvedCompactBar, .always, "choix compacte conservé")
        c.check(GuezMarkLoader.templateImage() != nil, "marque guez présente")
        c.check(GuezMarkLoader.tintedImage(color: GuezPalette.nsCoral, size: 18) != nil, "marque guez teintée")
        c.equal(BarTitleRenderer.worstLevel(tipSegments), .critical, "niveau le plus grave : critique")
        let okOnly = [BarSegment(provider: .openRouter, text: "76%", level: .ok)]
        c.equal(BarTitleRenderer.worstLevel(okOnly), .ok, "niveau le plus grave : sain")
        let compactTitle = BarTitleRenderer.compactAttributedTitle(snapshot: titleSnapshot)
        var compactAttachments = 0
        compactTitle.enumerateAttribute(.attachment, in: NSRange(location: 0, length: compactTitle.length)) { value, _, _ in
            if value != nil { compactAttachments += 1 }
        }
        c.equal(compactAttachments, 1, "barre compacte : une seule marque")
        c.equal(compactTitle.length, 1, "barre compacte : pas de texte de pourcentage")

        // MARK: Hover panel and palettes
        c.equal(ProviderID.routerPlus.shortName, "RouterPlus", "nom court RouterPlus")
        c.equal(ProviderID.openCodeGo.shortName, "OpenCode Go", "nom court OpenCode Go")
        c.equal(ProviderID.openRouter.shortName, "OpenRouter", "nom court OpenRouter")
        c.equal(ProviderID.grokUltra.shortName, "Grok Ultra", "nom court Grok Ultra")
        c.equal(
            PalettePreset.current(
                ok: AppConfig.defaultOKColor,
                warning: AppConfig.defaultWarningColor,
                critical: AppConfig.defaultCriticalColor
            ),
            .guez,
            "palette guez détectée"
        )
        c.equal(
            PalettePreset.current(ok: "#6FA8DC", warning: "#E0B15C", critical: "#D96C8A"),
            .daltonien,
            "palette daltonien détectée"
        )
        c.equal(
            PalettePreset.current(ok: "#123456", warning: "#E0B15C", critical: "#D96C8A"),
            .personnalisee,
            "palette personnalisée détectée"
        )
        c.equal(
            PalettePreset.current(ok: " #00e5c3 ", warning: "#ffd60a", critical: "#ff2e88"),
            .guez,
            "palette guez insensible à la casse"
        )

        // MARK: Square popover panel
        let popoverVisible = NSRect(x: 0, y: 0, width: 1920, height: 1055)
        let popoverButton = NSRect(x: 1700, y: 1033, width: 60, height: 22)
        let popoverFrame = PopoverPlacement.frame(
            contentSize: CGSize(width: 392, height: 600),
            buttonRect: popoverButton,
            visibleFrame: popoverVisible
        )
        c.equal(popoverFrame.origin.x, 1368, "popover aligné à droite de l'élément de la barre")
        c.equal(popoverFrame.origin.y, 429, "popover placé sous la barre des menus")
        c.equal(popoverFrame.width, 392, "popover : largeur fixe")
        c.equal(popoverFrame.height, 600, "popover : hauteur du contenu")
        let popoverLeft = PopoverPlacement.frame(
            contentSize: CGSize(width: 392, height: 600),
            buttonRect: NSRect(x: 100, y: 1033, width: 60, height: 22),
            visibleFrame: popoverVisible
        )
        c.equal(popoverLeft.origin.x, 6, "popover borné au bord gauche de l'écran")
        let popoverShort = PopoverPlacement.frame(
            contentSize: CGSize(width: 392, height: 600),
            buttonRect: NSRect(x: 1700, y: 500, width: 60, height: 22),
            visibleFrame: NSRect(x: 0, y: 0, width: 1920, height: 500)
        )
        c.equal(popoverShort.origin.y, 6, "popover borné en bas de l'écran")
        let popoverActions = PopoverActions(openSettings: {}, openAccounts: {}, refresh: {}, quit: {})
        let popoverController = PopoverPanelController(store: UsageStore(demo: true), actions: popoverActions)
        c.check(popoverController.debugFittingFrameInvariant(),
                "popover : la vue hôte garde la taille mesurée après recalcul")

        // MARK: Settings window centering
        let centeredFull = WindowPlacement.centered(
            size: CGSize(width: 800, height: 600),
            in: NSRect(x: 0, y: 0, width: 1920, height: 1080)
        )
        c.equal(centeredFull.origin.x, 560, "réglages centrés horizontalement")
        c.equal(centeredFull.origin.y, 240, "réglages centrés verticalement")
        let centeredVisible = WindowPlacement.centered(
            size: CGSize(width: 800, height: 600),
            in: NSRect(x: 0, y: 80, width: 1920, height: 975)
        )
        c.equal(centeredVisible.origin.x, 560, "réglages centrés dans la zone visible")
        c.equal(centeredVisible.origin.y, 268, "réglages centrés hors Dock et barre des menus")

        // MARK: Interface language
        c.equal(L10n.resolve(.fr), .fr, "langue forcée en français")
        c.equal(L10n.resolve(.en), .en, "langue forcée en anglais")
        c.equal(L10n.resolve(.system, preferred: "fr-FR"), .fr, "langue système française")
        c.equal(L10n.resolve(.system, preferred: "en-GB"), .en, "langue système anglaise")
        c.equal(L10n.resolve(.system, preferred: "de-DE"), .en, "langue système autre : anglais")
        c.equal(AppConfig.default.resolvedLanguage, .system, "langue système par défaut")

        var legacyConfig = AppConfig.default
        legacyConfig.compactBar = nil
        legacyConfig.language = nil
        let legacyData = try! JSONEncoder().encode(legacyConfig)
        let legacyDecoded = try! JSONDecoder().decode(AppConfig.self, from: legacyData).normalized()
        c.equal(legacyDecoded.resolvedLanguage, .system, "ancien config sans langue migré en système")
        c.equal(legacyDecoded.resolvedCompactBar, .auto, "ancien config sans barre compacte migré en auto")
        var englishConfig = AppConfig.default
        englishConfig.language = .en
        let englishData = try! JSONEncoder().encode(englishConfig)
        let englishDecoded = try! JSONDecoder().decode(AppConfig.self, from: englishData).normalized()
        c.equal(englishDecoded.resolvedLanguage, .en, "langue anglaise persistée")

        L10n.shared.set(.en)
        c.equal(T("Reste", "Remaining"), "Remaining", "traduction anglaise active")
        c.equal(DisplayMode.remaining.label, "Remaining", "libellé mode reste en anglais")
        c.equal(GoWindow.constrained.label, "Most constrained", "libellé fenêtre Go en anglais")
        c.equal(SeparatorStyle.dot.label, "Middle dot", "libellé séparateur en anglais")
        c.equal(CompactBarMode.always.label, "Always", "libellé barre compacte en anglais")
        c.equal(AppLanguage.system.label, "System", "libellé langue système en anglais")
        c.equal(Formatting.intPercent(92.917), "93%", "pourcentage lisible anglais")
        c.equal(Formatting.decimalPercent(2.482), "2.5%", "pourcentage décimal anglais")
        c.equal(Formatting.usd(15.236476625), "$15.24", "dollars à l'anglaise")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(2 * 86400 + 3 * 3600 + 60), now: base), "in 2d 3h", "reset relatif anglais jours")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(5400), now: base), "in 1h 30min", "reset relatif anglais heures")
        c.equal(Formatting.resetRelative(base.addingTimeInterval(-60), now: base), "now", "reset passé anglais")
        c.equal(Formatting.ordinalDay(1), "1st", "ordinal anglais 1st")
        c.equal(Formatting.ordinalDay(2), "2nd", "ordinal anglais 2nd")
        c.equal(Formatting.ordinalDay(3), "3rd", "ordinal anglais 3rd")
        c.equal(Formatting.ordinalDay(11), "11th", "ordinal anglais 11th")
        c.equal(Formatting.ordinalDay(21), "21st", "ordinal anglais 21st")
        c.equal(Formatting.compactTokens(1_500_000_000), "1.5 B", "tokens en milliards anglais")
        let enSegments = BarBuilder.segments(config: tipFiltered, readings: tipHealthy)
        c.equal(enSegments, [seg(nil, "All OK", .ok)], "filtre actif en anglais : All OK")
        let enTip = BarBuilder.tooltip(config: tipFiltered, readings: tipHealthy, segments: enSegments)
        c.equal(enTip, "guez\nEverything is above threshold", "infobulle anglaise : repli All OK")
        let enGo = try! OpenCodeGoProvider.parse(goJSON, config: AppConfig.default, now: Date())
        c.equal(enGo.meters.map { $0.label }, ["5 h window", "Week", "Month"], "OpenCode : libellés anglais")
        c.equal(enGo.headline, "Limited: Week", "OpenCode : résumé limité anglais")
        c.equal(GrokProvider.periodLabel("weekly"), "Weekly pool", "Grok : libellé anglais")
        c.equal(OpenRouterProvider.intervalShort("monthly"), "month", "OpenRouter : intervalle anglais")
        c.equal(OpenRouterProvider.scopeLabel("key_limit"), "Key", "OpenRouter : portée anglaise")
        L10n.shared.set(.fr)
        c.equal(T("Reste", "Remaining"), "Reste", "retour au français")
        c.equal(DisplayMode.remaining.label, "Reste", "libellé mode reste en français")

        // MARK: Child CLI environment
        let childEnv = ProcessRunner.childEnvironment(
            from: [
                "HOME": "/Users/test",
                "PATH": "/usr/bin:/bin",
                "OPENCODE": "1",
                "OPENCODE_CLIENT": "desktop",
                "OPENCODE_SESSION_ID": "ses_test",
                "OPENCODE_EXPERIMENTAL_ICON_DISCOVERY": "true",
                "PWD": "/Volumes/1.PP",
                "OLDPWD": "/Volumes/1.PP",
                "GROK_TOKEN": "x",
                "PROTON_PASS_AGENT_REASON": "guez"
            ],
            home: "/Users/test",
            workingDirectory: "/Users/test/Library/Application Support/guez",
            overrides: ["GUEZ_TEST_OVERRIDE": "ok"],
            allowedEnvPrefixes: ["GROK_", "XAI_", "OPENROUTER_", "ROUTERPLUS_"]
        )
        let strictEnv = ProcessRunner.childEnvironment(
            from: ["HOME": "/Users/test", "GROK_TOKEN": "x"],
            home: "/Users/test",
            workingDirectory: "/Users/test/Library/Application Support/guez"
        )
        c.equal(strictEnv["GROK_TOKEN"], nil, "environnement enfant : préfixe non autorisé retiré")
        c.equal(childEnv["OPENCODE"], nil, "environnement enfant : OPENCODE retiré")
        c.equal(childEnv["OPENCODE_CLIENT"], nil, "environnement enfant : OPENCODE_CLIENT retiré")
        c.equal(childEnv["OPENCODE_SESSION_ID"], nil, "environnement enfant : OPENCODE_SESSION_ID retiré")
        c.equal(childEnv["OPENCODE_EXPERIMENTAL_ICON_DISCOVERY"], nil, "environnement enfant : découverte d'icônes retirée")
        c.equal(childEnv["PWD"], "/Users/test/Library/Application Support/guez", "environnement enfant : PWD local neutre")
        c.equal(childEnv["OLDPWD"], nil, "environnement enfant : OLDPWD retiré")
        c.equal(childEnv["HOME"], "/Users/test", "environnement enfant : HOME conservé")
        c.check(childEnv["PATH"]?.contains("/opt/homebrew/bin") == true, "environnement enfant : PATH complété")
        c.equal(childEnv["GROK_TOKEN"], "x", "environnement enfant : variable Grok conservée")
        c.equal(childEnv["PROTON_PASS_AGENT_REASON"], nil, "environnement enfant : variable de gestionnaire de mots de passe non transmise aux CLI")
        c.equal(childEnv["GUEZ_TEST_OVERRIDE"], "ok", "environnement enfant : surcharge appliquée")
        let commandEnv = ProcessRunner.childEnvironment(
            from: [
                "HOME": "/Users/test",
                "PATH": "/usr/bin:/bin",
                "OP_SERVICE_ACCOUNT_TOKEN": "op-token",
                "BW_SESSION": "bw-session",
                "PASSWORD_STORE_DIR": "/Users/test/.password-store",
                "OPENCODE_CLIENT": "desktop"
            ],
            home: "/Users/test",
            workingDirectory: "/Users/test/Library/Application Support/guez",
            includePasswordManagerEnv: true
        )
        c.equal(commandEnv["OP_SERVICE_ACCOUNT_TOKEN"], "op-token", "environnement commande : jeton 1Password conservé")
        c.equal(commandEnv["BW_SESSION"], "bw-session", "environnement commande : session Bitwarden conservée")
        c.equal(commandEnv["PASSWORD_STORE_DIR"], "/Users/test/.password-store", "environnement commande : dossier pass conservé")
        c.equal(commandEnv["OPENCODE_CLIENT"], nil, "environnement commande : OPENCODE toujours retiré")

        // MARK: Dotted bar
        c.equal(DottedBarMetrics.dotCount(width: 300, dotSize: 4, spacing: 2), 50, "barre à points : nombre de points")
        c.equal(DottedBarMetrics.dotCount(width: 76, dotSize: 2, spacing: 1.5), 22, "barre à points fine : nombre de points")
        c.equal(DottedBarMetrics.dotCount(width: 0, dotSize: 4, spacing: 2), 0, "barre à points : largeur nulle")
        c.equal(DottedBarMetrics.filledCount(fraction: 0.5, count: 50), 25, "barre à points : moitié remplie")
        c.equal(DottedBarMetrics.filledCount(fraction: 0, count: 50), 0, "barre à points : vide")
        c.equal(DottedBarMetrics.filledCount(fraction: 1.2, count: 50), 50, "barre à points : pleine bornée")
        c.equal(DottedBarMetrics.filledCount(fraction: .nan, count: 50), 0, "barre à points : NaN sans point")
        c.close(DottedBarMetrics.gradientStartOpacity(fraction: 0), 0.30, "dégradé : départ discret à vide", tolerance: 0.0001)
        c.close(DottedBarMetrics.gradientStartOpacity(fraction: 0.5), 0.45, "dégradé : milieu", tolerance: 0.0001)
        c.close(DottedBarMetrics.gradientStartOpacity(fraction: 1), 0.60, "dégradé : plus marqué à plein", tolerance: 0.0001)
        c.equal(DottedBarMetrics.height(rows: 3, dotSize: 3, spacing: 2), 13, "barre à points : trois étages de 3 px")
        c.equal(DottedBarMetrics.height(rows: 3, dotSize: 2, spacing: 1.5), 9, "barre à points fine : trois étages de 2 px")
        c.equal(DottedBarMetrics.height(rows: 0, dotSize: 3, spacing: 2), 3, "barre à points : au moins un étage")

        // MARK: Key and command security
        c.equal(SecretRedactor.redact("clé sk-or-v1-abcdef1234567890 refusée"), "clé [redacted] refusée", "assainissement : clé OpenRouter")
        c.equal(SecretRedactor.redact("tm_vk_abcdef123456 et tm_mk_xyz987654321"), "[redacted] et [redacted]", "assainissement : clés RouterPlus")
        c.equal(SecretRedactor.redact("Authorization: Bearer abc.def-123"), "Authorization: [redacted]", "assainissement : jeton Bearer")
        c.equal(SecretRedactor.redact("Erreur réseau sans secret"), "Erreur réseau sans secret", "assainissement : texte ordinaire conservé")

        let memStore = InMemorySecretStore()
        try? memStore.write("valeur-test", for: .openRouter)
        c.equal(try? memStore.read(.openRouter) ?? nil, "valeur-test", "trousseau mémoire : écriture et lecture")
        try? memStore.write("valeur-maj", for: .openRouter)
        c.equal(try? memStore.read(.openRouter) ?? nil, "valeur-maj", "trousseau mémoire : mise à jour")
        try? memStore.delete(.openRouter)
        c.equal(try? memStore.read(.openRouter) ?? nil, nil, "trousseau mémoire : suppression")
        try? memStore.write("a", for: .openRouter)
        try? memStore.write("b", for: .routerPlusInference)
        try? memStore.deleteAll()
        c.equal(try? memStore.read(.routerPlusInference) ?? nil, nil, "trousseau mémoire : suppression globale")

        if case .success(let commandValue) = SecretCommandRunner.run("printf 'cle-depuis-commande\\n'") {
            c.equal(commandValue, "cle-depuis-commande", "commande externe : lecture de la sortie standard")
        } else {
            c.check(false, "commande externe : lecture de la sortie standard")
        }
        if case .failure = SecretCommandRunner.run("printf ''") {
            c.check(true, "commande externe : sortie vide refusée")
        } else {
            c.check(false, "commande externe : sortie vide refusée")
        }
        if case .failure(let error) = SecretCommandRunner.run("printf 'sk-or-v1-secret1234567890' >&2; exit 1") {
            c.check(!error.localizedDescription.contains("sk-or-v1-secret1234567890"), "commande externe : erreur assainie")
        } else {
            c.check(false, "commande externe : erreur assainie")
        }

        var pathConfig = AppConfig.default
        pathConfig.openCodeCLIPath = "  /opt/homebrew/bin/opencode-cli  "
        pathConfig.grokCLIPath = "   "
        let pathClean = pathConfig.normalized()
        c.equal(pathClean.openCodeCLIPath, "/opt/homebrew/bin/opencode-cli", "chemin CLI OpenCode nettoyé")
        c.equal(pathClean.grokCLIPath, nil, "chemin CLI Grok vide remplacé par nil")

        let demoReadings = DemoData.readings
        c.equal(demoReadings.count, 4, "démo : quatre fournisseurs")
        c.equal(demoReadings[.openRouter]?.usedPercent, 63.0, "démo : OpenRouter 63 %")
        c.equal(DemoData.config.language, .en, "démo : interface anglaise")
        c.equal(DemoData.config.displayMode, .used, "démo : mode utilisé")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("guez-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let settingsURL = tempDir.appendingPathComponent("secret-settings.json")
        let mem = InMemorySecretStore()
        let credStore = CredentialsStore(store: mem, settingsURL: settingsURL, migratePlaintext: false)
        credStore.credentials.openRouterKey = "sk-or-v1-test-key"
        c.equal(try? mem.read(.openRouter) ?? nil, "sk-or-v1-test-key", "credentials : clé écrite dans le trousseau")
        credStore.storageMode = .command
        c.equal(try? mem.read(.openRouter) ?? nil, nil, "credentials : clés supprimées du trousseau en mode commande")
        credStore.commands.openRouter = "printf 'sk-or-v1-commande\\n'"
        let savedSettings = AppPaths.loadSecretSettings(from: settingsURL)
        c.equal(savedSettings.storageMode, .command, "credentials : mode commande persisté")
        c.equal(savedSettings.commands.openRouter, "printf 'sk-or-v1-commande\\n'", "credentials : commande persistée")
        credStore.clearAllSecrets()
        c.equal(credStore.commands.isEmpty, true, "credentials : commandes effacées")

        // Migrates a legacy plaintext credentials.json to the Keychain.
        let legacyURL = tempDir.appendingPathComponent("credentials.json")
        let legacyCredentialsData = try! JSONEncoder().encode(Credentials(routerPlusInferenceKey: "", routerPlusManagementKey: "", openRouterKey: "sk-or-v1-legacy"))
        try? legacyCredentialsData.write(to: legacyURL)
        let mem2 = InMemorySecretStore()
        let migratedStore = CredentialsStore(store: mem2, settingsURL: settingsURL, plaintextURL: legacyURL, migratePlaintext: true)
        c.equal(try? mem2.read(.openRouter) ?? nil, "sk-or-v1-legacy", "migration : clé déplacée dans le trousseau")
        c.equal(FileManager.default.fileExists(atPath: legacyURL.path), false, "migration : fichier en clair supprimé")
        c.equal(migratedStore.credentials.openRouterKey, "sk-or-v1-legacy", "migration : clé chargée en mémoire")

        // Environment mode: read by name, no disk writes.
        let envURL = tempDir.appendingPathComponent("secret-settings-env.json")
        let fakeEnv = ["OPENROUTER_API_KEY": "sk-or-v1-env", "ROUTERPLUS_INFERENCE_KEY": "tm_vk_env"]
        let envStore = CredentialsStore(
            store: InMemorySecretStore(),
            settingsURL: envURL,
            plaintextURL: tempDir.appendingPathComponent("absent.json"),
            migratePlaintext: false,
            environmentProvider: { fakeEnv }
        )
        c.equal(envStore.isConfigured, false, "environnement : non configuré sans clé")
        envStore.storageMode = .environment
        c.equal(envStore.isConfigured, true, "environnement : configuré avec variables présentes")
        let envResolved = envStore.resolveEnvironment()
        c.equal(envResolved.openRouterKey, "sk-or-v1-env", "environnement : clé OpenRouter lue")
        c.equal(envResolved.routerPlusInferenceKey, "tm_vk_env", "environnement : clé RouterPlus lue")
        c.equal(envResolved.routerPlusManagementKey, "", "environnement : clé absente laissée vide")
        c.equal(envStore.credentials.openRouterKey, "sk-or-v1-env", "environnement : clés chargées en mémoire")
        c.equal(AppPaths.loadSecretSettings(from: envURL).storageMode, .environment, "environnement : mode persisté")
        c.equal(AppPaths.loadSecretSettings(from: envURL).environment.openRouter, "OPENROUTER_API_KEY", "environnement : nom de variable persisté")

        let missingEnvStore = CredentialsStore(
            store: InMemorySecretStore(),
            settingsURL: tempDir.appendingPathComponent("secret-settings-missing.json"),
            plaintextURL: tempDir.appendingPathComponent("absent2.json"),
            migratePlaintext: false,
            environmentProvider: { [:] }
        )
        missingEnvStore.storageMode = .environment
        c.equal(missingEnvStore.isConfigured, false, "environnement : non configuré si variables absentes")
        c.equal(missingEnvStore.resolveEnvironment().isEmpty, true, "environnement : aucune clé si variables absentes")

        // Legacy secret-settings.json without environment field: compatible decoding.
        let oldSettingsData = "{\"storageMode\":\"command\",\"commands\":{\"openRouter\":\"echo test\",\"routerPlusInference\":\"\",\"routerPlusManagement\":\"\"}}".data(using: .utf8)!
        let oldSettings = try! JSONDecoder().decode(SecretSettings.self, from: oldSettingsData)
        c.equal(oldSettings.storageMode, .command, "réglages secrets : ancien format conservé")
        c.equal(oldSettings.environment.openRouter, "OPENROUTER_API_KEY", "réglages secrets : environnement par défaut ajouté")

        // Non-destructive migration: an existing Keychain key is not erased
        // by an empty field in the legacy file.
        let partialURL = tempDir.appendingPathComponent("credentials-partial.json")
        let partialData = try! JSONEncoder().encode(Credentials(routerPlusInferenceKey: "", routerPlusManagementKey: "", openRouterKey: "sk-or-v1-partial"))
        try? partialData.write(to: partialURL)
        let mem3 = InMemorySecretStore()
        try? mem3.write("tm_vk_existing", for: .routerPlusInference)
        let partialSettingsURL = tempDir.appendingPathComponent("secret-settings-partial.json")
        let partialSettings = SecretSettings(storageMode: .command, commands: SecretCommands(routerPlusInference: "", routerPlusManagement: "", openRouter: "echo test"), environment: SecretEnvironment())
        try? JSONEncoder().encode(partialSettings).write(to: partialSettingsURL)
        let partialStore = CredentialsStore(store: mem3, settingsURL: partialSettingsURL, plaintextURL: partialURL, migratePlaintext: true)
        c.equal(try? mem3.read(.routerPlusInference) ?? nil, "tm_vk_existing", "migration : clé existante du trousseau conservée")
        c.equal(try? mem3.read(.openRouter) ?? nil, "sk-or-v1-partial", "migration : nouvelle clé ajoutée au trousseau")
        c.equal(FileManager.default.fileExists(atPath: partialURL.path), false, "migration : fichier partiel supprimé")
        c.equal(partialStore.storageMode, .keychain, "migration : mode Trousseau forcé")
        c.equal(AppPaths.loadSecretSettings(from: partialSettingsURL).storageMode, .keychain, "migration : mode Trousseau persisté")

        // isConfigured per mode.
        let configuredStore = CredentialsStore(store: InMemorySecretStore(), settingsURL: tempDir.appendingPathComponent("secret-settings-configured.json"), plaintextURL: tempDir.appendingPathComponent("absent3.json"), migratePlaintext: false)
        c.equal(configuredStore.isConfigured, false, "configuration : vide au départ")
        configuredStore.credentials.openRouterKey = "sk-or-v1-x"
        c.equal(configuredStore.isConfigured, true, "configuration : clé Trousseau détectée")
        configuredStore.storageMode = .command
        configuredStore.commands.openRouter = "printf x"
        c.equal(configuredStore.isConfigured, true, "configuration : commande détectée")

        // Per-key availability and provider readiness.
        let keyStore = CredentialsStore(store: InMemorySecretStore(), settingsURL: tempDir.appendingPathComponent("secret-settings-keys.json"), plaintextURL: tempDir.appendingPathComponent("absent4.json"), migratePlaintext: false)
        c.equal(keyStore.isAvailable(.openRouter), false, "disponibilité : clé OpenRouter absente")
        c.equal(keyStore.isAvailable(.routerPlusManagement), false, "disponibilité : clé de gestion absente")
        keyStore.credentials.openRouterKey = "sk-or-v1-x"
        keyStore.credentials.routerPlusManagementKey = "tm_mk_x"
        c.equal(keyStore.isAvailable(.openRouter), true, "disponibilité : clé OpenRouter présente")
        c.equal(keyStore.isAvailable(.routerPlusManagement), true, "disponibilité : clé de gestion présente")
        c.equal(keyStore.isAvailable(.routerPlusInference), false, "disponibilité : clé d'inférence absente")
        let demoReady = UsageStore(demo: true)
        c.equal(demoReady.isProviderReady(.openCodeGo), true, "prêt : CLI OpenCode détecté en démo")
        c.equal(demoReady.isProviderReady(.grokUltra), true, "prêt : CLI Grok détecté en démo")
        c.equal(demoReady.isProviderReady(.routerPlus), false, "prêt : RouterPlus sans clé")
        c.equal(demoReady.needsSetup, false, "prêt : pas de configuration requise avec CLI")
        let demoEmpty = UsageStore(demo: true, emptyDemo: true)
        c.equal(demoEmpty.isProviderReady(.openCodeGo), false, "prêt : CLI OpenCode absent en démo vide")
        c.equal(demoEmpty.needsSetup, true, "prêt : configuration requise en démo vide")
        setenv("GUEZ_FORCE_ONBOARDING", "1", 1)
        c.equal(demoReady.needsSetup, true, "prêt : onboarding forcé par variable d'environnement")
        unsetenv("GUEZ_FORCE_ONBOARDING")
        L10n.shared.set(.fr)
        c.equal(ProviderFailure.http(401).message, "Clé refusée. Vérifiez-la dans Comptes.", "erreur 401 : message clair")
        c.equal(ProviderFailure.http(429).message, "Trop de requêtes. Nouvel essai automatique.", "erreur 429 : message clair")
        c.equal(ProviderFailure.url(URLError(.notConnectedToInternet)).message, "Pas de connexion Internet.", "erreur réseau : message clair")

        // MARK: Additional providers
        c.equal(ProviderID.allCases.count, 27, "vingt-sept fournisseurs disponibles")
        c.equal(ProviderID.anthropic.displayName, "Anthropic Claude", "nom Anthropic")
        c.equal(ProviderID.anthropic.defaultBadge, "CL", "sigle Anthropic")
        c.equal(ProviderID.anthropic.category, .spend, "Anthropic : dépense")
        c.equal(ProviderID.zai.category, .quota, "Z.ai : quota")
        c.equal(ProviderID.deepSeek.category, .balance, "DeepSeek : solde")
        c.equal(ProviderID.anthropic.requiredKeys, [.anthropicAdmin], "Anthropic : clé admin requise")
        c.equal(ProviderID.routerPlus.requiredKeys, [.routerPlusManagement], "RouterPlus : clé management requise")
        c.equal(ProviderID.openCodeGo.isCLIProvider, true, "OpenCode Go : CLI")
        c.equal(ProviderID.anthropic.keySpecs.count, 1, "Anthropic : un champ de clé")
        c.equal(ProviderID.routerPlus.keySpecs.count, 2, "RouterPlus : deux champs de clé")
        c.equal(AppConfig.default.providers.count, 27, "config par défaut : vingt-sept fournisseurs")
        c.equal(AppConfig.default.providers.filter { $0.enabled }.count, 4, "config par défaut : quatre forfaits activés")
        c.equal(AppConfig.default.providers.first(where: { $0.id == .anthropic })?.enabled, false, "nouveau fournisseur désactivé par défaut")
        c.equal(AppConfig.default.providers.first(where: { $0.id == .openCodeGo })?.enabled, true, "forfait d'origine activé par défaut")

        var extraCreds = Credentials()
        extraCreds.set("sk-ant-admin01-test", for: .anthropicAdmin)
        c.equal(extraCreds.value(for: .anthropicAdmin), "sk-ant-admin01-test", "credentials : clé supplémentaire")
        c.equal(extraCreds.value(for: .deepSeek), "", "credentials : clé absente vide")
        let extraData = try! JSONEncoder().encode(extraCreds)
        let extraDecoded = try! JSONDecoder().decode(Credentials.self, from: extraData)
        c.equal(extraDecoded.value(for: .anthropicAdmin), "sk-ant-admin01-test", "credentials : clé supplémentaire persistée")
        let legacyCreds = try! JSONDecoder().decode(Credentials.self, from: "{\"openRouterKey\":\"sk-or-v1-x\"}".data(using: .utf8)!)
        c.equal(legacyCreds.openRouterKey, "sk-or-v1-x", "credentials : ancien format conservé")
        c.equal(legacyCreds.value(for: .anthropicAdmin), "", "credentials : ancien format sans clé supplémentaire")
        c.equal(SecretKey.anthropicAdmin.defaultEnvironmentName, "ANTHROPIC_ADMIN_KEY", "variable Anthropic par défaut")
        c.equal(SecretKey.anthropicAdmin.provider, .anthropic, "clé Anthropic liée au fournisseur")
        var extraEnv = SecretEnvironment()
        c.equal(extraEnv.name(for: .anthropicAdmin), "ANTHROPIC_ADMIN_KEY", "environnement : nom par défaut")
        extraEnv.setName("MY_ANTHROPIC_KEY", for: .anthropicAdmin)
        c.equal(extraEnv.name(for: .anthropicAdmin), "MY_ANTHROPIC_KEY", "environnement : nom personnalisé")
        var extraCmds = SecretCommands()
        extraCmds.set("echo x", for: .anthropicAdmin)
        c.equal(extraCmds.value(for: .anthropicAdmin), "echo x", "commande : clé supplémentaire")
        keyStore.credentials.set("sk-ant-admin01-x", for: .anthropicAdmin)
        c.equal(keyStore.isAvailable(.anthropicAdmin), true, "disponibilité : clé Anthropic présente")
        c.equal(demoReady.isProviderReady(.anthropic), false, "prêt : Anthropic sans clé")

        let deepSeekJSON = "{\"is_available\":true,\"balance_infos\":[{\"currency\":\"CNY\",\"total_balance\":\"10.00\"},{\"currency\":\"USD\",\"total_balance\":\"5.50\",\"granted_balance\":\"1.00\",\"topped_up_balance\":\"4.50\"}]}".data(using: .utf8)!
        let deepSeekReading = try! DeepSeekProvider.parse(deepSeekJSON, now: Date())
        c.equal(deepSeekReading.primaryValue, "$5,50", "DeepSeek : solde USD choisi")
        c.equal(deepSeekReading.limited, false, "DeepSeek : disponible")
        c.equal(deepSeekReading.notes.count, 2, "DeepSeek : détail offert et rechargé")
        let deepSeekEmpty = try! DeepSeekProvider.parse("{\"is_available\":false,\"balance_infos\":[{\"currency\":\"USD\",\"total_balance\":\"0.00\"}]}".data(using: .utf8)!, now: Date())
        c.equal(deepSeekEmpty.limited, true, "DeepSeek : solde vide limité")

        let moonshotJSON = "{\"code\":0,\"data\":{\"available_balance\":49.58894,\"voucher_balance\":46.58893,\"cash_balance\":3.00001},\"status\":true}".data(using: .utf8)!
        let moonshotReading = try! MoonshotProvider.parse(moonshotJSON, now: Date())
        c.equal(moonshotReading.primaryValue, "$49,59", "Moonshot : solde disponible")
        c.equal(moonshotReading.limited, false, "Moonshot : non limité")
        let moonshotZero = try! MoonshotProvider.parse("{\"code\":0,\"data\":{\"available_balance\":0,\"voucher_balance\":0,\"cash_balance\":0},\"status\":true}".data(using: .utf8)!, now: Date())
        c.equal(moonshotZero.limited, true, "Moonshot : solde nul limité")

        let anthropicJSON = "{\"data\":[{\"results\":[{\"amount\":\"123.45\",\"currency\":\"USD\"}]},{\"results\":[{\"amount\":\"76.55\",\"currency\":\"USD\"}]}],\"has_more\":false}".data(using: .utf8)!
        let anthropicReading = try! AnthropicProvider.parse(anthropicJSON, now: Date())
        c.equal(anthropicReading.primaryValue, "$2,00", "Anthropic : montants en cents convertis")
        c.equal(anthropicReading.limited, false, "Anthropic : dépense sans limite")
        let openAIJSON = "{\"data\":[{\"results\":[{\"amount\":{\"value\":1.25,\"currency\":\"usd\"}}]},{\"results\":[{\"amount\":{\"value\":2.5,\"currency\":\"usd\"}}]}],\"has_more\":false}".data(using: .utf8)!
        let openAIReading = try! OpenAIProvider.parse(openAIJSON, now: Date())
        c.equal(openAIReading.primaryValue, "$3,75", "OpenAI : dépense du mois")

        let zaiJSON = "{\"code\":200,\"success\":true,\"data\":{\"level\":\"lite\",\"limits\":[{\"type\":\"TOKENS_LIMIT\",\"unit\":3,\"number\":5,\"percentage\":20,\"nextResetTime\":1797252896934},{\"type\":\"TOKENS_LIMIT\",\"unit\":6,\"number\":1,\"percentage\":4,\"nextResetTime\":1797839532983},{\"type\":\"TIME_LIMIT\",\"unit\":5,\"number\":1,\"percentage\":0}]}}".data(using: .utf8)!
        let zaiReading = try! ZaiProvider.parse(zaiJSON, now: Date())
        c.equal(zaiReading.meters.count, 2, "Z.ai : deux fenêtres")
        c.equal(zaiReading.meters.map { $0.label }, ["Fenêtre 5 h", "Semaine"], "Z.ai : libellés")
        c.equal(zaiReading.remainingPercent, 80, "Z.ai : fenêtre la plus contrainte")
        c.equal(zaiReading.plan, "lite", "Z.ai : niveau du forfait")
        c.equal(zaiReading.limited, false, "Z.ai : non limité")
        let zaiLimited = try! ZaiProvider.parse("{\"code\":200,\"success\":true,\"data\":{\"limits\":[{\"type\":\"CREDIT_LIMIT\",\"unit\":3,\"number\":5,\"percentage\":100}]}}".data(using: .utf8)!, now: Date())
        c.equal(zaiLimited.limited, true, "Z.ai : crédit épuisé limité")

        let minimaxJSON = "{\"model_remains\":[{\"model_name\":\"general\",\"current_interval_used_percent\":\"8%\",\"current_interval_total_percent\":\"100%\",\"current_interval_status\":1,\"end_time\":1796731215319,\"current_weekly_used_percent\":\"19%\",\"current_weekly_total_percent\":\"100%\",\"current_weekly_status\":1,\"weekly_end_time\":1797274352477}],\"base_resp\":{\"status_code\":0,\"status_msg\":\"success\"}}".data(using: .utf8)!
        let minimaxReading = try! MiniMaxProvider.parse(minimaxJSON, now: Date())
        c.equal(minimaxReading.meters.count, 2, "MiniMax : deux fenêtres")
        c.equal(minimaxReading.remainingPercent, 81, "MiniMax : semaine la plus contrainte")
        c.equal(minimaxReading.limited, false, "MiniMax : non limité")
        let minimaxUnlimited = try! MiniMaxProvider.parse("{\"model_remains\":[{\"model_name\":\"general\",\"current_interval_used_percent\":\"8%\",\"current_interval_total_percent\":\"100%\",\"current_interval_status\":1,\"current_weekly_status\":3}],\"base_resp\":{\"status_code\":0}}".data(using: .utf8)!, now: Date())
        c.equal(minimaxUnlimited.meters.count, 1, "MiniMax : fenêtre sans limite ignorée")
        var minimaxThrows = false
        do { _ = try MiniMaxProvider.parse("{\"base_resp\":{\"status_code\":1016,\"status_msg\":\"invalid api key\"}}".data(using: .utf8)!) } catch { minimaxThrows = true }
        c.check(minimaxThrows, "MiniMax : code d'erreur métier lève une erreur")

        let syntheticJSON = "{\"planWeeklyLimit\":{\"nextRegenAt\":\"2026-12-22T20:40:06Z\",\"percentRemaining\":31.18,\"nextRegenPercent\":2},\"search\":{\"hourly\":{\"limit\":250,\"requests\":10,\"renewsAt\":\"2026-12-22T20:39:26Z\"}}}".data(using: .utf8)!
        let syntheticReading = try! SyntheticProvider.parse(syntheticJSON, now: Date())
        c.equal(syntheticReading.meters.count, 1, "Synthetic : une fenêtre hebdomadaire")
        c.close(syntheticReading.remainingPercent ?? -1, 31.18, "Synthetic : reste hebdomadaire", tolerance: 0.0001)
        c.check(syntheticReading.notes.contains(where: { $0.contains("Recherche") }), "Synthetic : note recherche")
        let syntheticLegacy = try! SyntheticProvider.parse("{\"rollingFiveHourLimit\":{\"remaining\":27,\"max\":135,\"nextTickAt\":\"2026-11-21T10:30:00Z\"},\"weeklyTokenLimit\":{\"nextRegenAt\":\"2026-11-25T00:00:00Z\",\"percentRemaining\":75}}".data(using: .utf8)!, now: Date())
        c.equal(syntheticLegacy.meters.count, 2, "Synthetic : ancien format deux fenêtres")
        c.close(syntheticLegacy.meters.first(where: { $0.id == "5h" })?.remainingPercent ?? -1, 20, "Synthetic : fenêtre 5 h à 20 %", tolerance: 0.0001)

        let elevenJSON = "{\"tier\":\"starter\",\"character_count\":1000,\"character_limit\":10000,\"next_character_count_reset_unix\":1738356858,\"status\":\"active\"}".data(using: .utf8)!
        let elevenReading = try! ElevenLabsProvider.parse(elevenJSON, now: Date())
        c.close(elevenReading.remainingPercent ?? -1, 90, "ElevenLabs : reste 90 %", tolerance: 0.0001)
        c.equal(elevenReading.plan, "starter", "ElevenLabs : formule")
        c.equal(elevenReading.limited, false, "ElevenLabs : non limité")

        let cursorJSON = "{\"totalUsageEventsCount\":2,\"usageEvents\":[{\"chargedCents\":21.36232},{\"chargedCents\":\"37.33\"}],\"pagination\":{\"numPages\":1,\"currentPage\":1,\"hasNextPage\":false}}".data(using: .utf8)!
        let cursorReading = try! CursorProvider.parse(cursorJSON, now: Date())
        c.equal(cursorReading.primaryValue, "$0,59", "Cursor : dépense en cents")
        c.check(cursorReading.notes.contains(where: { $0.contains("2 événements") }), "Cursor : nombre d'événements")

        let githubJSON = "{\"user\":\"monalisa\",\"usageItems\":[{\"product\":\"Copilot AI Credits\",\"sku\":\"AI Credit\",\"model\":\"GPT-5\",\"unitType\":\"ai-credits\",\"pricePerUnit\":0.01,\"grossQuantity\":100,\"grossAmount\":1,\"discountQuantity\":0,\"discountAmount\":0,\"netQuantity\":100,\"netAmount\":1}]}".data(using: .utf8)!
        let githubReading = try! GitHubCopilotProvider.parse(githubJSON, now: Date())
        c.equal(githubReading.primaryValue, "$1,00", "GitHub Copilot : montant net")
        c.check(githubReading.notes.contains(where: { $0.contains("100 crédits IA") }), "GitHub Copilot : crédits IA")

        let togetherJSON = "{\"data\":[{\"date\":\"2026-12-01\",\"line_items\":[{\"type\":\"usage\",\"product_name\":\"Tokens\",\"cost\":\"1.25\"},{\"type\":\"fixed\",\"product_name\":\"Reservation\",\"cost\":\"2.50\"}]}],\"next_cursor\":null,\"currency\":\"USD\"}".data(using: .utf8)!
        let togetherReading = try! TogetherProvider.parse(togetherJSON, now: Date())
        c.equal(togetherReading.primaryValue, "$3,75", "Together : somme des lignes")

        let fireworksJSON = "{\"lineItems\":[{\"totalCost\":{\"currencyCode\":\"USD\",\"units\":\"1\",\"nanos\":500000000}},{\"totalCost\":{\"currencyCode\":\"USD\",\"units\":\"2\",\"nanos\":0}}]}".data(using: .utf8)!
        let fireworksReading = try! FireworksProvider.parse(fireworksJSON, now: Date())
        c.equal(fireworksReading.primaryValue, "$3,50", "Fireworks : unités et nanos")

        let stabilityReading = try! StabilityProvider.parse("{\"credits\":123.45}".data(using: .utf8)!, now: Date())
        c.check(stabilityReading.primaryValue?.contains("123") == true, "Stability : crédits")
        c.equal(stabilityReading.limited, false, "Stability : crédits positifs")

        let deepgramReading = try! DeepgramProvider.parse("{\"balances\":[{\"balance_id\":\"a\",\"amount\":10.5,\"units\":\"USD\"},{\"balance_id\":\"b\",\"amount\":2.25,\"units\":\"USD\"}]}".data(using: .utf8)!, now: Date(), projectName: "Prod")
        c.equal(deepgramReading.primaryValue, "$12,75", "Deepgram : somme des soldes")
        c.check(deepgramReading.notes.contains(where: { $0.contains("Prod") }), "Deepgram : nom du projet")

        let vercelJSONL = "{\"BilledCost\":\"2.5\",\"BillingCurrency\":\"USD\"}\n{\"BilledCost\":\"1.25\",\"BillingCurrency\":\"USD\"}\n".data(using: .utf8)!
        let vercelReading = try! VercelProvider.parse(vercelJSONL, now: Date())
        c.equal(vercelReading.primaryValue, "$3,75", "Vercel : JSONL FOCUS")

        let monthDate = Formatting.parseISO("2026-12-28T13:30:00Z")!
        c.equal(Formatting.monthKeyUTC(monthDate), "2026-12", "mois UTC")
        c.equal(Formatting.isoDateString(Formatting.startOfMonthUTC(monthDate)), "2026-12-01", "début de mois UTC")
        c.equal(Formatting.isoDateString(Formatting.startOfNextMonthUTC(monthDate)), "2027-01-01", "mois suivant UTC")
        c.check(Formatting.currency(12.5, code: "CNY").hasPrefix("¥"), "format yuan")
        c.check(Formatting.currency(12.5, code: "EUR").hasPrefix("EUR"), "format devise générique")
        c.equal(SecretRedactor.redact("fw_abcdefghijklmnop1234"), "[redacted]", "assainissement : clé Fireworks")
        c.equal(SecretRedactor.redact("Authorization: Token abcdefghijklmnop1234"), "Authorization: [redacted]", "assainissement : jeton Token")

        var spendConfig = AppConfig.default
        spendConfig.providers = [
            ProviderConfig(id: .deepSeek, enabled: true, badge: "DS"),
            ProviderConfig(id: .anthropic, enabled: true, badge: "CL")
        ]
        let spendReadings: [ProviderID: ProviderReading] = [
            .deepSeek: try! DeepSeekProvider.parse(deepSeekJSON, now: Date()),
            .anthropic: try! AnthropicProvider.parse(anthropicJSON, now: Date())
        ]
        let spendSegments = BarBuilder.segments(config: spendConfig, readings: spendReadings)
        c.equal(spendSegments.map { $0.text }, ["$5,50", "$2,00"], "barre : soldes et dépenses affichés")
        c.equal(spendSegments.map { $0.level }, [.ok, .ok], "barre : solde et dépense sans limite en vert")
        let spendTooltip = BarBuilder.tooltip(config: spendConfig, readings: spendReadings, segments: spendSegments)
        c.check(spendTooltip.contains("DeepSeek : $5,50 solde"), "infobulle : solde DeepSeek")
        let spendAccessibility = BarBuilder.accessibilityLabel(config: spendConfig, readings: spendReadings, segments: spendSegments)
        c.check(spendAccessibility.contains("Anthropic Claude : $2,00 ce mois"), "accessibilité : dépense Anthropic")
        let zeroDeepSeek = try! DeepSeekProvider.parse("{\"is_available\":false,\"balance_infos\":[{\"currency\":\"USD\",\"total_balance\":\"0.00\"}]}".data(using: .utf8)!, now: Date())
        let zeroSegments = BarBuilder.segments(config: spendConfig, readings: [.deepSeek: zeroDeepSeek])
        c.equal(zeroSegments.first?.level, .critical, "barre : solde épuisé en critique")
        c.equal(ProviderID.allCases.filter { $0.category == .quota }.count, 16, "seize fournisseurs de quota")
        c.equal(ProviderID.allCases.filter { $0.category == .balance }.count, 4, "quatre fournisseurs de solde")
        c.equal(ProviderID.allCases.filter { $0.category == .spend }.count, 7, "sept fournisseurs de dépense")

        // MARK: Second wave: CLI and OAuth providers
        c.equal(ProviderID.codex.isCLIProvider, true, "Codex : CLI")
        c.equal(ProviderID.claudeCode.isLocalSourceProvider, true, "Claude Code : source locale")
        c.equal(ProviderID.gemini.isLocalSourceProvider, true, "Gemini : source locale")
        c.equal(ProviderID.claudeCode.statusText(ready: true), "Source détectée", "statut source locale prête")
        c.equal(ProviderID.codex.statusText(ready: false), "Non installé", "statut CLI absente")
        c.equal(ProviderID.codex.requiredKeys, [], "Codex : aucune clé")
        c.equal(ProviderID.claudeCode.keySpecs.count, 0, "Claude Code : aucun champ de clé")
        c.equal(AppConfig.default.providers.first(where: { $0.id == .codex })?.enabled, false, "Codex désactivé par défaut")
        c.equal(AppConfig.default.resolvedClaudeCodeOAuth, false, "Claude OAuth désactivé par défaut")
        c.equal(AppConfig.default.resolvedClaudeCodeStatuslineBridge, false, "pont statusline désactivé par défaut")

        let antigravityJSON = "{\"status\":\"SUCCESS\",\"command\":{\"name\":\"usage\",\"data\":{\"groups\":[{\"name\":\"Gemini Models\",\"buckets\":[{\"id\":\"g5\",\"name\":\"5 h\",\"window\":\"5h\",\"remaining_fraction\":0.8,\"reset_time\":\"2026-12-28T18:00:00Z\"},{\"id\":\"gw\",\"window\":\"weekly\",\"remaining_fraction\":0.4,\"reset_time\":\"2027-01-04T00:00:00Z\"}]}]}}}".data(using: .utf8)!
        let antigravityReading = try! AntigravityProvider.parse(antigravityJSON, now: Date())
        c.equal(antigravityReading.meters.count, 2, "Antigravity : deux fenêtres")
        c.close(antigravityReading.remainingPercent ?? -1, 40, "Antigravity : fenêtre la plus contrainte", tolerance: 0.0001)
        c.equal(antigravityReading.meters.first(where: { $0.id.hasSuffix("gw") })?.resetsAt, Formatting.parseISO("2027-01-04T00:00:00Z"), "Antigravity : date de reset")

        let codexAppText = "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{}}\n{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"rateLimits\":{\"limitId\":\"codex\",\"planType\":\"plus\",\"primary\":{\"usedPercent\":12.5,\"windowDurationMins\":300,\"resetsAt\":1798500000},\"secondary\":{\"usedPercent\":41.2,\"windowDurationMins\":10080,\"resetsAt\":1799000000}},\"rateLimitResetCredits\":{\"availableCount\":2}}}\n"
        let codexReading = try! CodexProvider.parseAppServer(codexAppText, now: Date())
        c.equal(codexReading.meters.count, 2, "Codex app-server : deux fenêtres")
        c.close(codexReading.remainingPercent ?? -1, 58.8, "Codex app-server : reste hebdomadaire", tolerance: 0.0001)
        c.equal(codexReading.plan, "Plus", "Codex app-server : formule")
        c.check(codexReading.notes.contains(where: { $0.contains("2") }), "Codex app-server : crédits de reset")

        let codexWhamJSON = "{\"plan_type\":\"pro\",\"rate_limit\":{\"primary_window\":{\"used_percent\":10,\"limit_window_seconds\":18000,\"reset_at\":1798500000},\"secondary_window\":{\"used_percent\":50,\"limit_window_seconds\":604800,\"reset_at\":1799000000}}}".data(using: .utf8)!
        let codexWhamReading = try! CodexProvider.parseWham(codexWhamJSON, now: Date())
        c.close(codexWhamReading.remainingPercent ?? -1, 50, "Codex wham : reste hebdomadaire", tolerance: 0.0001)
        c.equal(codexWhamReading.plan, "Pro", "Codex wham : formule")

        let copilotBody = "{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"quotaSnapshots\":{\"premium_interactions\":{\"isUnlimitedEntitlement\":false,\"entitlementRequests\":300,\"usedRequests\":75,\"remainingPercentage\":75,\"resetDate\":\"2027-01-01T00:00:00Z\"},\"chat\":{\"isUnlimitedEntitlement\":true,\"entitlementRequests\":0,\"usedRequests\":0}}}}"
        let copilotText = "Content-Length: \(copilotBody.utf8.count)\r\n\r\n\(copilotBody)"
        let copilotReading = try! CopilotCLIProvider.parse(copilotText, now: Date())
        c.equal(copilotReading.meters.count, 1, "Copilot CLI : forfait illimité ignoré")
        c.close(copilotReading.remainingPercent ?? -1, 75, "Copilot CLI : reste", tolerance: 0.0001)

        let cursorText = "Plan: Pro\nMonthly limit: 25%\nNext reset: January 6, 08:00\n"
        let cursorCLIReading = try! CursorCLIProvider.parse(cursorText, now: Formatting.parseISO("2026-12-28T12:00:00Z")!)
        c.equal(cursorCLIReading.plan, "Pro", "Cursor CLI : formule")
        c.close(cursorCLIReading.remainingPercent ?? -1, 75, "Cursor CLI : reste mensuel", tolerance: 0.0001)
        c.equal(cursorCLIReading.meters.first?.resetsAt, Formatting.parseISO("2027-01-06T08:00:00Z"), "Cursor CLI : prochain reset")
        let cursorWeeklyText = "Plan: Ultra\nWeekly limit: 12%\nNext reset: January 2, 14:19\n"
        let cursorWeeklyReading = try! CursorCLIProvider.parse(cursorWeeklyText, now: Formatting.parseISO("2026-12-28T12:00:00Z")!)
        c.equal(cursorWeeklyReading.meters.first?.id, "weekly", "Cursor CLI : limite hebdomadaire")
        c.close(cursorWeeklyReading.remainingPercent ?? -1, 88, "Cursor CLI : reste hebdomadaire", tolerance: 0.0001)
        c.equal(cursorWeeklyReading.meters.first?.resetsAt, Formatting.parseISO("2027-01-02T14:19:00Z"), "Cursor CLI : reset hebdomadaire")

        let ampText = """
        Signed in as user@example.com (team)
        Amp Free: 61% remaining today (resets daily)
        Amp Megawatt Tier: agent usage $18.57 of $20 remaining (93%), orb usage 732.8h of 750h a1.small orb hours remaining (98%) - period 2026-09-13 to 2026-10-13, resets upon renewal in 27 days
        Individual credits: $25.64 remaining
        Workspace Test Team: $7.25 remaining
        """
        let ampReading = try! AmpProvider.parse(ampText, now: Date())
        c.equal(ampReading.meters.count, 2, "Amp : deux fenêtres")
        c.equal(ampReading.plan, "Megawatt", "Amp : formule")
        c.close(ampReading.meters.first(where: { $0.id == "amp-free-daily" })?.remainingPercent ?? -1, 61, "Amp Free : reste quotidien", tolerance: 0.0001)
        c.close(ampReading.meters.first(where: { $0.id == "amp-tier" })?.remainingPercent ?? -1, 92.85, "Amp Tier : reste", tolerance: 0.0001)
        c.check(ampReading.notes.contains(where: { $0.contains("25") }), "Amp : crédits individuels en note")

        let kiroText = """
        ┏━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
        ┃                                                          | KIRO FREE      ┃
        ┣━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┫
        ┃ Monthly credits:                                                          ┃
        ┃ ████████████████████████████████████████████████████████ 25% (resets on 01/01) ┃
        ┃                              (12.50 of 50 covered in plan)                 ┃
        ┃ Bonus credits:                                                            ┃
        ┃ 0.00/100 credits used, expires in 88 days                                 ┃
        ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
        """
        let kiroReading = try! KiroProvider.parse(kiroText, now: Formatting.parseISO("2026-12-28T12:00:00Z")!)
        c.equal(kiroReading.plan, "KIRO FREE", "Kiro : formule")
        c.equal(kiroReading.meters.count, 2, "Kiro : crédits mensuels et bonus")
        c.close(kiroReading.meters.first(where: { $0.id == "monthly" })?.usedPercent ?? -1, 25, "Kiro : pourcentage utilisé", tolerance: 0.0001)
        c.equal(kiroReading.meters.first(where: { $0.id == "monthly" })?.resetsAt, Formatting.parseISO("2027-01-01T00:00:00Z"), "Kiro : date de reset")

        let claudeStatusJSON = "{\"model\":{\"display_name\":\"Opus\"},\"rate_limits\":{\"five_hour\":{\"used_percentage\":23.5,\"resets_at\":1738425600},\"seven_day\":{\"used_percentage\":41.2,\"resets_at\":1738857600}}}".data(using: .utf8)!
        let claudeStatusReading = try! ClaudeCodeProvider.parseStatusline(claudeStatusJSON, now: Date())
        c.equal(claudeStatusReading.meters.count, 2, "Claude statusline : deux fenêtres")
        c.close(claudeStatusReading.remainingPercent ?? -1, 58.8, "Claude statusline : reste hebdomadaire", tolerance: 0.0001)
        c.check(claudeStatusReading.notes.contains(where: { $0.contains("Opus") }), "Claude statusline : modèle en note")

        let claudeOAuthJSON = "{\"five_hour\":{\"utilization\":10,\"resets_at\":\"2026-12-28T18:00:00Z\"},\"seven_day\":{\"utilization\":60,\"resets_at\":\"2027-01-04T00:00:00Z\"},\"extra_usage\":{\"is_enabled\":true,\"monthly_limit\":1000,\"used_credits\":250}}".data(using: .utf8)!
        let claudeOAuthReading = try! ClaudeCodeProvider.parseOAuthUsage(claudeOAuthJSON, now: Date())
        c.close(claudeOAuthReading.remainingPercent ?? -1, 40, "Claude OAuth : reste hebdomadaire", tolerance: 0.0001)
        c.check(claudeOAuthReading.notes.contains(where: { $0.contains("2,50") }), "Claude OAuth : usage supplémentaire en note")

        let geminiQuotaJSON = "{\"buckets\":[{\"modelId\":\"gemini-2.5-pro\",\"tokenType\":\"REQUESTS\",\"remainingFraction\":0.8,\"resetTime\":\"2026-12-29T00:00:00Z\"},{\"modelId\":\"gemini-2.5-pro\",\"tokenType\":\"TOKENS\",\"remainingFraction\":0.5,\"resetTime\":\"2026-12-29T00:00:00Z\"},{\"modelId\":\"gemini-2.5-flash\",\"remainingFraction\":0.9}]}".data(using: .utf8)!
        let geminiReading = try! GeminiOAuthProvider.parseQuota(geminiQuotaJSON, now: Date())
        c.equal(geminiReading.meters.count, 2, "Gemini : un compteur par modèle")
        c.close(geminiReading.meters.first(where: { $0.id == "gemini-gemini-2.5-pro" })?.remainingPercent ?? -1, 50, "Gemini : bucket le plus contraint", tolerance: 0.0001)
        c.close(geminiReading.remainingPercent ?? -1, 50, "Gemini : reste principal", tolerance: 0.0001)

        // Claude Code statusline bridge: install, run, uninstall in a temporary home.
        let bridgeClaude = tempDir.appendingPathComponent("claude-bridge")
        let bridgeSupport = tempDir.appendingPathComponent("support-bridge")
        try? FileManager.default.createDirectory(at: bridgeClaude, withIntermediateDirectories: true)
        let originalSettings = "{\"theme\":\"dark\",\"statusLine\":{\"type\":\"command\",\"command\":\"echo old\"}}"
        try? originalSettings.write(to: ClaudeStatuslineBridge.settingsURL(in: bridgeClaude), atomically: true, encoding: .utf8)
        try? ClaudeStatuslineBridge.install(claudeDirectory: bridgeClaude, supportDirectory: bridgeSupport)
        c.equal(ClaudeStatuslineBridge.checkInstalled(claudeDirectory: bridgeClaude, supportDirectory: bridgeSupport), true, "pont statusline : installé")
        let installedData = try! Data(contentsOf: ClaudeStatuslineBridge.settingsURL(in: bridgeClaude))
        let installedRoot = try! JSONSerialization.jsonObject(with: installedData) as! [String: Any]
        c.equal(installedRoot["theme"] as? String, "dark", "pont statusline : réglages conservés")
        let installedStatusLine = installedRoot["statusLine"] as? [String: Any]
        c.equal(installedStatusLine?["command"] as? String, ClaudeStatuslineBridge.command(for: bridgeSupport), "pont statusline : commande enregistrée")
        c.equal(FileManager.default.fileExists(atPath: ClaudeStatuslineBridge.backupURL(in: bridgeClaude).path), true, "pont statusline : sauvegarde créée")
        let sampleStatusline = "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":12}}}"
        let bridgeRun = ProcessRunner.runSession(executable: "/bin/sh",
                                                 arguments: [ClaudeStatuslineBridge.scriptURL(in: bridgeSupport).path],
                                                 stdinText: sampleStatusline, timeout: 5, closeStdinAfterWrite: true)
        c.equal(bridgeRun.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "old", "pont statusline : ancienne statusline conservée")
        let captured = try? String(contentsOf: ClaudeStatuslineBridge.statuslineURL(in: bridgeSupport), encoding: .utf8)
        c.equal(captured, sampleStatusline, "pont statusline : JSON capturé")
        try? ClaudeStatuslineBridge.uninstall(claudeDirectory: bridgeClaude, supportDirectory: bridgeSupport)
        let restoredData = try! Data(contentsOf: ClaudeStatuslineBridge.settingsURL(in: bridgeClaude))
        let restoredRoot = try! JSONSerialization.jsonObject(with: restoredData) as! [String: Any]
        let restoredStatusLine = restoredRoot["statusLine"] as? [String: Any]
        c.equal(restoredStatusLine?["command"] as? String, "echo old", "pont statusline : ancienne commande restaurée")
        c.equal(ClaudeStatuslineBridge.checkInstalled(claudeDirectory: bridgeClaude, supportDirectory: bridgeSupport), false, "pont statusline : désinstallé")

        // Sensitive file removal.
        let sensitiveURL = tempDir.appendingPathComponent("sensitive.txt")
        try? Data("contenu-sensible".utf8).write(to: sensitiveURL)
        AppPaths.secureRemove(at: sensitiveURL)
        c.equal(FileManager.default.fileExists(atPath: sensitiveURL.path), false, "effacement : fichier sensible supprimé")
        try? FileManager.default.removeItem(at: tempDir)

        // Real macOS Keychain test, disabled by default to avoid an authorization prompt
        // in an unexpected environment. Enable with GUEZ_TEST_KEYCHAIN=1.
        if ProcessInfo.processInfo.environment["GUEZ_TEST_KEYCHAIN"] == "1" {
            let service = "dev.guez.selftest.\(UUID().uuidString)"
            let keychain = KeychainSecretStore(service: service)
            do {
                try keychain.write("valeur-trousseau", for: .openRouter)
                c.equal(try keychain.read(.openRouter) ?? nil, "valeur-trousseau", "trousseau macOS : écriture et lecture")
                try keychain.write("valeur-trousseau-2", for: .openRouter)
                c.equal(try keychain.read(.openRouter) ?? nil, "valeur-trousseau-2", "trousseau macOS : mise à jour")
                try keychain.delete(.openRouter)
                c.equal(try keychain.read(.openRouter) ?? nil, nil, "trousseau macOS : suppression")

                // Full integration: CredentialsStore writes to the real Keychain,
                // then removes items when leaving Keychain mode.
                let realDir = FileManager.default.temporaryDirectory.appendingPathComponent("guez-keychain-\(UUID().uuidString)")
                try? FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
                let realStore = CredentialsStore(
                    store: keychain,
                    settingsURL: realDir.appendingPathComponent("secret-settings.json"),
                    plaintextURL: realDir.appendingPathComponent("absent.json"),
                    migratePlaintext: false
                )
                realStore.credentials.openRouterKey = "sk-or-v1-keychain-test"
                c.equal(try keychain.read(.openRouter) ?? nil, "sk-or-v1-keychain-test", "trousseau macOS : clé écrite par CredentialsStore")
                c.equal(realStore.isConfigured, true, "trousseau macOS : configuration détectée")
                realStore.storageMode = .command
                c.equal(try keychain.read(.openRouter) ?? nil, nil, "trousseau macOS : clés supprimées en quittant le mode Trousseau")
                try? FileManager.default.removeItem(at: realDir)
            } catch {
                c.check(false, "trousseau macOS : \(error.localizedDescription)")
            }
        }

        if c.failed > 0 {
            print("ÉCHECS (\(c.failed)) :")
            for failure in c.failures {
                print("  - \(failure)")
            }
        }
        return (c.failed == 0, c.passed, c.total)
    }
}

private enum Formatter {
    static let isoDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
