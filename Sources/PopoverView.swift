import SwiftUI

struct PopoverActions {
    var openSettings: () -> Void
    var openAccounts: () -> Void
    var refresh: () -> Void
    var quit: () -> Void
}

struct PopoverView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared
    let actions: PopoverActions

    private var enabled: [ProviderConfig] {
        store.config.providers.filter { $0.enabled }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if enabled.isEmpty {
                emptyState
            } else if store.needsSetup {
                onboarding
            } else {
                tableBox
            }
            footer
        }
        .frame(width: 392)
        .background(GuezPalette.background)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: 4) {
            HStack(alignment: .center, spacing: 5) {
                Text("guez")
                    .font(.unbounded(17))
                    .foregroundStyle(GuezPalette.cream)
                Rectangle()
                    .fill(GuezPalette.coral)
                    .frame(width: 5, height: 5)
            }
            if store.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .tint(GuezPalette.coral)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 10, weight: .medium))
                    Text(updateTime)
                        .font(.rubik(11, .regular))
                }
                .foregroundStyle(GuezPalette.muted)
                .help(updateHelp)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var updateTime: String {
        guard let last = store.lastRefreshFinished ?? store.latestDataDate else { return "…" }
        return Formatting.timeOnly(last)
    }

    private var updateHelp: String {
        guard let last = store.lastRefreshFinished ?? store.latestDataDate else {
            return T("En attente des données", "Waiting for data")
        }
        return T("Mis à jour \(Formatting.updatedText(last))", "Updated \(Formatting.updatedText(last))")
    }

    private var tableBox: some View {
        VStack(spacing: 0) {
            ForEach(Array(enabled.enumerated()), id: \.element.id) { _, provider in
                ProviderBlock(
                    provider: provider,
                    reading: store.readings[provider.id],
                    config: store.config,
                    hiddenByFilter: store.readings[provider.id].map { store.isHiddenByFilter($0) } ?? false
                )
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity)
        .background(GuezPalette.surface)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text(T("Aucun forfait activé", "No plan enabled"))
                .font(.rubik(13, .semibold))
                .foregroundStyle(GuezPalette.cream)
            PopoverActionButton(title: T("Réglages", "Settings"), systemImage: "slider.horizontal.3", action: actions.openSettings)
                .frame(width: 170)
                .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private var detectedCLIs: [String] {
        var names: [String] = []
        if store.openCodeCLIPath != nil { names.append("opencode-cli") }
        if store.grokCLIPath != nil { names.append("grok") }
        return names
    }

    private var onboardingStatus: String {
        let clis = detectedCLIs
        if !clis.isEmpty {
            return T("Détecté : \(clis.joined(separator: ", "))", "Detected: \(clis.joined(separator: ", "))")
        }
        return T("Aucune clé ni CLI détecté pour l'instant.", "No key or CLI detected yet.")
    }

    private var onboarding: some View {
        VStack(spacing: 12) {
            Text(T("Bienvenue dans guez", "Welcome to guez"))
                .font(.unbounded(14))
                .foregroundStyle(GuezPalette.cream)
            Text(T("Ajoutez vos clés API ou connectez vos CLI pour suivre vos forfaits.",
                   "Add your API keys or connect your CLIs to track your plans."))
                .font(.rubik(11.5, .regular))
                .foregroundStyle(GuezPalette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 7) {
                onboardingStep("1", T("Choisissez le stockage : Trousseau macOS, variables d'environnement ou commande externe.",
                                      "Choose storage: macOS Keychain, environment variables or an external command."))
                onboardingStep("2", T("Renseignez vos clés ou les chemins des CLI dans Comptes.",
                                      "Enter your keys or CLI paths in Accounts."))
                onboardingStep("3", T("Testez la connexion, puis fermez les réglages.",
                                      "Test the connection, then close Settings."))
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: detectedCLIs.isEmpty ? "circle.dashed" : "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(detectedCLIs.isEmpty ? GuezPalette.faint : GuezPalette.ok)
                        .frame(width: 16, height: 16)
                    Text(onboardingStatus)
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GuezPalette.surface)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
            PopoverActionButton(title: T("Configurer", "Set up"), systemImage: "key.fill", action: actions.openAccounts)
                .frame(width: 180)
                .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func onboardingStep(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.rubik(10, .bold))
                .foregroundStyle(GuezPalette.background)
                .frame(width: 16, height: 16)
                .background(GuezPalette.coral)
            Text(text)
                .font(.rubik(11, .regular))
                .foregroundStyle(GuezPalette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        HStack(spacing: 0) {
            PopoverActionButton(title: T("Actualiser", "Refresh"), systemImage: "arrow.clockwise", disabled: store.isRefreshing, action: actions.refresh)
            Rectangle().fill(GuezPalette.border).frame(width: 1)
            PopoverActionButton(title: T("Réglages", "Settings"), systemImage: "slider.horizontal.3", action: actions.openSettings)
            Rectangle().fill(GuezPalette.border).frame(width: 1)
            PopoverActionButton(title: T("Quitter", "Quit"), systemImage: "power", action: actions.quit)
        }
        .frame(height: 36)
        .background(GuezPalette.surface)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

// MARK: - Action bar

private struct PopoverActionButton: View {
    let title: String
    let systemImage: String
    var disabled: Bool = false
    let action: () -> Void
    @StateObject private var hover = HoverState()

    private var isHovering: Bool { hover.hovering && !disabled }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(disabled ? GuezPalette.faint : (isHovering ? GuezPalette.coral : GuezPalette.muted))
                Text(title)
                    .font(.rubik(12, .medium))
                    .foregroundStyle(disabled ? GuezPalette.faint : (isHovering ? GuezPalette.cream : GuezPalette.muted))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(isHovering ? GuezPalette.surface2 : GuezPalette.surface)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableActionStyle())
        .disabled(disabled)
        .onHover { hover.hovering = $0 }
        .accessibilityLabel(title)
    }
}

private struct PressableActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Provider row

private struct ProviderBlock: View {
    let provider: ProviderConfig
    let reading: ProviderReading?
    let config: AppConfig
    let hiddenByFilter: Bool

    private var hasData: Bool { reading?.hasData == true }

    private var level: HealthLevel {
        guard let reading, reading.hasData else { return .unknown }
        return HealthRules.level(for: reading, config: config)
    }

    private var shownPercent: Double? {
        guard let reading, reading.hasData, let remaining = reading.remainingPercent else { return nil }
        if config.displayMode == .remaining { return remaining }
        return reading.usedPercent ?? max(0, min(100, 100 - remaining))
    }

    private var primaryValue: String {
        guard hasData else { return "?" }
        guard let shown = shownPercent else { return "--" }
        return "\(Formatting.roundedInt(shown))%"
    }

    private var primaryCaption: String {
        guard hasData else { return T("indisponible", "unavailable") }
        guard shownPercent != nil else { return T("sans plafond", "no limit") }
        return config.displayMode == .remaining ? T("restant", "remaining") : T("utilisé", "used")
    }

    private var fraction: Double {
        guard let shown = shownPercent else { return 0 }
        return Formatting.clampPercent(shown) / 100.0
    }

    private var accent: Color {
        config.color(for: level)
    }

    /// Small tag next to the name: plan or useful window, without repeating the name.
    private var tagText: String? {
        guard let reading, reading.hasData else { return nil }
        switch provider.id {
        case .routerPlus:
            if let plan = reading.plan, !plan.isEmpty {
                return T("\(plan) · estimé", "\(plan) · estimated")
            }
            return T("estimé", "estimated")
        case .openRouter:
            guard let plan = reading.plan else { return nil }
            if L10n.shared.language == .fr {
                return plan.replacingOccurrences(of: "Plafond clé", with: "clé")
            }
            return plan.replacingOccurrences(of: "Key limit", with: "key")
        case .openCodeGo:
            return nil
        case .grokUltra:
            if let plan = reading.plan, !plan.isEmpty, !provider.id.displayName.localizedCaseInsensitiveContains(plan) {
                return plan
            }
            return nil
        }
    }

    /// The window or budget carrying the primary value.
    private var primaryMeter: Meter? {
        guard let reading, reading.hasData else { return nil }
        if let remaining = reading.remainingPercent,
           let match = reading.meters.first(where: { abs($0.remainingPercent - remaining) < 0.01 }) {
            return match
        }
        return reading.meters.first
    }

    /// Other OpenCode Go windows, on one discreet line.
    private var otherWindows: [(label: String, value: String)] {
        guard provider.id == .openCodeGo, let reading, reading.hasData, reading.meters.count > 1 else { return [] }
        let primary = primaryMeter
        return reading.meters.compactMap { meter in
            if let primary, meter.id == primary.id { return nil }
            let shown = config.displayMode == .remaining ? meter.remainingPercent : meter.usedPercent
            return (shortWindowLabel(meter), "\(Formatting.roundedInt(shown))%")
        }
    }

    private func shortWindowLabel(_ meter: Meter) -> String {
        switch meter.id {
        case "rolling": return "5 h"
        case "weekly": return T("sem.", "wk")
        case "monthly": return T("mois", "mo")
        default: return meter.label.lowercased()
        }
    }

    private var subtitleLead: String {
        guard let reading else { return T("En attente…", "Waiting…") }
        guard reading.hasData else { return T("Indisponible", "Unavailable") }
        if provider.id == .openCodeGo {
            return primaryMeter?.label ?? ""
        }
        if provider.id == .grokUltra {
            return ""
        }
        if let headline = reading.headline, !headline.isEmpty {
            if L10n.shared.language == .fr {
                return headline.replacingOccurrences(of: " restants sur ", with: " sur ")
            }
            return headline.replacingOccurrences(of: " remaining of ", with: " of ")
        }
        return reading.primaryLabel
    }

    private var resetSuffix: String? {
        guard let resets = primaryMeter?.resetsAt else { return nil }
        let relative = Formatting.resetRelative(resets)
        return T("reset \(relative)", "resets \(relative)")
    }

    private var showLimitedTag: Bool {
        guard provider.id == .openCodeGo, let reading, reading.hasData else { return false }
        return reading.limited
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ProviderIcon(provider: provider.id, size: 16, color: accent)
                Text(provider.id.displayName)
                    .font(.rubik(13, .semibold))
                    .foregroundStyle(GuezPalette.cream)
                    .lineLimit(1)
                if let tag = tagText {
                    Text(tag)
                        .font(.rubik(10.5, .regular))
                        .foregroundStyle(GuezPalette.faint)
                        .lineLimit(1)
                }
                if hiddenByFilter {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(GuezPalette.faint)
                        .help(T("Masqué de la barre par le filtre", "Hidden from bar by filter"))
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(primaryValue)
                    .font(.rubik(22, .extraBold))
                    .foregroundStyle(accent)
                Text(primaryCaption)
                    .font(.rubik(10.5, .regular))
                    .foregroundStyle(GuezPalette.muted)
            }

            HStack(spacing: 5) {
                if !subtitleLead.isEmpty {
                    Text(subtitleLead)
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.muted)
                        .lineLimit(1)
                }
                if showLimitedTag {
                    Text(subtitleLead.isEmpty ? T("limité", "limited") : T("· limité", "· limited"))
                        .font(.rubik(10.5, .semibold))
                        .foregroundStyle(config.color(for: .critical))
                }
                if let resetSuffix {
                    Text(subtitleLead.isEmpty && !showLimitedTag ? resetSuffix : "· \(resetSuffix)")
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.muted)
                        .lineLimit(1)
                }
            }

            progressBar

            if !otherWindows.isEmpty {
                HStack(spacing: 12) {
                    ForEach(Array(otherWindows.enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 4) {
                            Text(item.label)
                                .foregroundStyle(GuezPalette.faint)
                            Text(item.value)
                                .foregroundStyle(GuezPalette.muted)
                        }
                        .font(.rubik(10.5, .regular))
                    }
                }
            }

            if let error = reading?.error, !error.isEmpty {
                errorLine(error, stale: hasData)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var progressBar: some View {
        DottedBar(fraction: fraction, color: accent, rows: 3, dotSize: 3, spacing: 2)
            .animation(.easeOut(duration: 0.2), value: fraction)
    }

    private func errorLine(_ message: String, stale: Bool) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Rectangle()
                .fill(GuezPalette.warning)
                .frame(width: 2)
            Text(stale ? T("Hors ligne · dernières données conservées", "Offline · last data kept") : message)
                .font(.rubik(10.5, .regular))
                .foregroundStyle(GuezPalette.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
