import Foundation

/// Données de démonstration déterministes pour les captures, la vidéo et les tests visuels.
/// Aucune requête réseau, aucun accès au Trousseau, aucun fichier utilisateur.
enum DemoData {
    static let updatedAt: Date = {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: "2026-12-28T13:30:00Z") ?? Date(timeIntervalSince1970: 1_798_464_600)
    }()

    static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso) ?? updatedAt
    }

    static var config: AppConfig {
        var config = AppConfig.default
        config.providers = [
            ProviderConfig(id: .routerPlus, enabled: true, badge: "RP"),
            ProviderConfig(id: .openCodeGo, enabled: true, badge: "GO"),
            ProviderConfig(id: .openRouter, enabled: true, badge: "OR"),
            ProviderConfig(id: .grokUltra, enabled: true, badge: "GK")
        ]
        config.displayMode = .used
        config.separator = .space
        config.filterEnabled = false
        config.filterMaxRemaining = 40
        config.warningThreshold = 30
        config.criticalThreshold = 10
        config.refreshMinutes = 1
        config.goWindow = .constrained
        config.routerPlusPlan = .plus
        config.routerPlusCycleDay = 27
        config.compactBar = .auto
        config.language = .en
        return config
    }

    static var readings: [ProviderID: ProviderReading] {
        [
            .routerPlus: ProviderReading(
                provider: .routerPlus,
                updatedAt: updatedAt,
                plan: "Pass Plus",
                primaryLabel: "Monthly cycle (since the 27)",
                usedPercent: 18.4,
                remainingPercent: 81.6,
                limited: false,
                headline: "$212.16 remaining of $260.00",
                meters: [
                    Meter(
                        id: "routerplus-pass",
                        label: "Pass DeepSeek",
                        usedPercent: 18.4,
                        remainingPercent: 81.6,
                        resetsAt: date("2027-01-27T00:00:00Z"),
                        limited: false,
                        detail: "$47.84 used of $260.00"
                    )
                ],
                notes: [
                    "Estimate: cycle tokens × Pass rate.",
                    "Credit balance: $0.00",
                    "1,284 requests · 42.6 M input · 1.8 M output"
                ],
                error: nil
            ),
            .openCodeGo: ProviderReading(
                provider: .openCodeGo,
                updatedAt: updatedAt,
                plan: nil,
                primaryLabel: "Most constrained window",
                usedPercent: 42.0,
                remainingPercent: 58.0,
                limited: false,
                headline: "No limit reached",
                meters: [
                    Meter(
                        id: "rolling",
                        label: "5 h window",
                        usedPercent: 12.0,
                        remainingPercent: 88.0,
                        resetsAt: date("2026-12-28T18:59:00Z"),
                        limited: false,
                        detail: nil
                    ),
                    Meter(
                        id: "weekly",
                        label: "Week",
                        usedPercent: 28.0,
                        remainingPercent: 72.0,
                        resetsAt: date("2027-01-04T00:00:00Z"),
                        limited: false,
                        detail: nil
                    ),
                    Meter(
                        id: "monthly",
                        label: "Month",
                        usedPercent: 42.0,
                        remainingPercent: 58.0,
                        resetsAt: date("2027-01-20T16:27:00Z"),
                        limited: false,
                        detail: nil
                    )
                ],
                notes: [],
                error: nil
            ),
            .openRouter: ProviderReading(
                provider: .openRouter,
                updatedAt: updatedAt,
                plan: "Key limit · month",
                primaryLabel: "Monthly key limit",
                usedPercent: 63.0,
                remainingPercent: 37.0,
                limited: false,
                headline: "$7.40 remaining of $20.00",
                meters: [
                    Meter(
                        id: "or-budget-0",
                        label: "Key · month",
                        usedPercent: 63.0,
                        remainingPercent: 37.0,
                        resetsAt: date("2027-01-01T00:00:00Z"),
                        limited: false,
                        detail: "$12.60 used of $20.00"
                    ),
                    Meter(
                        id: "or-budget-1",
                        label: "Workspace · day",
                        usedPercent: 8.0,
                        remainingPercent: 92.0,
                        resetsAt: date("2026-12-29T00:00:00Z"),
                        limited: false,
                        detail: "$0.40 used of $5.00"
                    ),
                    Meter(
                        id: "or-budget-2",
                        label: "Workspace · week",
                        usedPercent: 22.0,
                        remainingPercent: 78.0,
                        resetsAt: date("2027-01-04T00:00:00Z"),
                        limited: false,
                        detail: "$2.20 used of $10.00"
                    ),
                    Meter(
                        id: "or-budget-3",
                        label: "Workspace · month",
                        usedPercent: 45.0,
                        remainingPercent: 55.0,
                        resetsAt: date("2027-01-01T00:00:00Z"),
                        limited: false,
                        detail: "$9.00 used of $20.00"
                    )
                ],
                notes: ["Spent: $0.40 today · $2.20 this week · $12.60 this month"],
                error: nil
            ),
            .grokUltra: ProviderReading(
                provider: .grokUltra,
                updatedAt: updatedAt,
                plan: "Ultra",
                primaryLabel: "Weekly pool",
                usedPercent: 27.0,
                remainingPercent: 73.0,
                limited: false,
                headline: "27.0% of pool used",
                meters: [
                    Meter(
                        id: "grok-pool",
                        label: "Weekly pool",
                        usedPercent: 27.0,
                        remainingPercent: 73.0,
                        resetsAt: date("2027-01-02T13:19:00Z"),
                        limited: false,
                        detail: nil
                    )
                ],
                notes: [],
                error: nil
            )
        ]
    }
}
