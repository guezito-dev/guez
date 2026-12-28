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
            Text(T("Aucun fournisseur activé", "No provider enabled"))
                .font(.rubik(13, .semibold))
                .foregroundStyle(GuezPalette.cream)
            PopoverActionButton(title: T("Réglages", "Settings"), systemImage: "slider.horizontal.3", action: actions.openSettings)
                .frame(width: 170)
                .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private var onboardingRows: [(provider: ProviderID, status: String, ready: Bool)] {
        let ids = ProviderID.allCases.filter { $0.isOriginal || store.isProviderReady($0) }
        return ids.map { id in
            let ready = store.isProviderReady(id)
            return (id, id.statusText(ready: ready), ready)
        }
    }

    private var onboarding: some View {
        VStack(spacing: 12) {
            Text(T("Bienvenue dans guez", "Welcome to guez"))
                .font(.unbounded(14))
                .foregroundStyle(GuezPalette.cream)
            Text(T("Ajoutez seulement ce qui manque. Le reste est détecté automatiquement.",
                   "Add only what is missing. Everything else is detected automatically."))
                .font(.rubik(11.5, .regular))
                .foregroundStyle(GuezPalette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(Array(onboardingRows.enumerated()), id: \.element.provider) { index, row in
                    if index > 0 {
                        GuezHairline().padding(.horizontal, 12)
                    }
                    HStack(spacing: 8) {
                        ProviderIcon(provider: row.provider, size: 14,
                                     color: row.ready ? GuezPalette.ok : GuezPalette.faint)
                        Text(row.provider.displayName)
                            .font(.rubik(11.5, .medium))
                            .foregroundStyle(GuezPalette.cream)
                        Spacer(minLength: 8)
                        Text(row.status)
                            .font(.rubik(10.5, .regular))
                            .foregroundStyle(row.ready ? GuezPalette.ok : GuezPalette.muted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
            .background(GuezPalette.surface)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
            Text(T("D'autres fournisseurs sont disponibles dans Comptes.",
                   "More providers are available in Accounts."))
                .font(.rubik(10.5, .regular))
                .foregroundStyle(GuezPalette.faint)
                .multilineTextAlignment(.center)
            PopoverActionButton(title: T("Configurer", "Set up"), systemImage: "key.fill", action: actions.openAccounts)
                .frame(width: 180)
                .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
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
        if let value = reading?.primaryValue, !value.isEmpty { return value }
        guard let shown = shownPercent else { return "--" }
        return "\(Formatting.roundedInt(shown))%"
    }

    private var primaryCaption: String {
        guard hasData else { return T("indisponible", "unavailable") }
        if let value = reading?.primaryValue, !value.isEmpty {
            return reading?.primaryLabel ?? ""
        }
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
        default:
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

    /// Other quota windows, on one discreet line.
    private var otherWindows: [(label: String, value: String)] {
        guard provider.id != .openRouter, let reading, reading.hasData, reading.meters.count > 1 else { return [] }
        let primary = primaryMeter
        return reading.meters.compactMap { meter in
            if let primary, meter.id == primary.id { return nil }
            let shown = config.displayMode == .remaining ? meter.remainingPercent : meter.usedPercent
            return (shortWindowLabel(meter), "\(Formatting.roundedInt(shown))%")
        }
    }

    private func shortWindowLabel(_ meter: Meter) -> String {
        switch meter.id {
        case "rolling", "5h": return "5 h"
        case "weekly", "week": return T("sem.", "wk")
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
        if provider.id.category == .quota && reading.meters.count > 1 {
            return primaryMeter?.label ?? ""
        }
        if let value = reading.primaryValue, !value.isEmpty {
            return reading.notes.first ?? ""
        }
        if let headline = reading.headline, !headline.isEmpty {
            let isRemainingHeadline = headline.contains(" restants sur ") || headline.contains(" remaining of ")
            if isRemainingHeadline {
                if config.displayMode == .remaining {
                    return headline
                }
                if let detail = primaryMeter?.detail, !detail.isEmpty {
                    return detail
                }
            }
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
        guard let reading, reading.hasData else { return false }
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

            if showsProgressBar {
                progressBar
            }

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

    private var showsProgressBar: Bool {
        guard let reading, reading.hasData else { return false }
        return reading.remainingPercent != nil || !reading.meters.isEmpty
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
