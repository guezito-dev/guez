import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum SettingsTab: Int, CaseIterable, Identifiable {
    case providers = 0
    case colors = 1
    case accounts = 2
    case general = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .providers: return T("Fournisseurs", "Providers")
        case .colors: return T("Couleurs", "Colors")
        case .accounts: return T("Comptes", "Accounts")
        case .general: return T("Général", "General")
        }
    }

    var icon: String {
        switch self {
        case .providers: return "square.stack.3d.up.fill"
        case .colors: return "paintpalette.fill"
        case .accounts: return "key.fill"
        case .general: return "gearshape.fill"
        }
    }
}

private final class TabSelection: ObservableObject {
    @Published var tab: SettingsTab
    init(_ tab: SettingsTab) { self.tab = tab }
}

private final class HoverFlag: ObservableObject {
    @Published var isHovering = false
}

struct SettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var credentials: CredentialsStore
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var selection: TabSelection

    init(store: UsageStore, credentials: CredentialsStore, initialTab: SettingsTab = .providers) {
        self.store = store
        self.credentials = credentials
        _selection = StateObject(wrappedValue: TabSelection(initialTab))
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(GuezPalette.borderSoft)
                .frame(width: 1)
            ScrollView {
                Group {
                    switch selection.tab {
                    case .providers:
                        ProvidersSettingsView(store: store)
                    case .colors:
                        ColorsSettingsView(store: store)
                    case .accounts:
                        AccountsSettingsView(store: store, credentials: credentials)
                    case .general:
                        GeneralSettingsView(store: store)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: 800, height: 600)
        .background(GuezPalette.background)
        .preferredColorScheme(.dark)
        .tint(GuezPalette.coral)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text("guez")
                    .font(.unbounded(16))
                    .foregroundStyle(GuezPalette.cream)
                Rectangle()
                    .fill(GuezPalette.coral)
                    .frame(width: 5, height: 5)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(SettingsTab.allCases) { tab in
                    SidebarTabRow(tab: tab, selected: selection.tab == tab,
                                  needsAttention: tab == .accounts && store.needsSetup) {
                        selection.tab = tab
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 0)

            Text("version \(AppIdentity.version)")
                .font(.rubik(10.5, .regular))
                .foregroundStyle(GuezPalette.faint)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .frame(width: 200, alignment: .leading)
        .background(GuezPalette.background)
    }
}

// MARK: - Navigation and layout

private struct SidebarTabRow: View {
    let tab: SettingsTab
    let selected: Bool
    var needsAttention: Bool = false
    let action: () -> Void
    @StateObject private var hover = HoverFlag()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: tab.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
                Text(tab.title)
                    .font(.rubik(12.5, selected ? .semibold : .medium))
                Spacer(minLength: 0)
                if needsAttention {
                    Rectangle()
                        .fill(GuezPalette.coral)
                        .frame(width: 5, height: 5)
                }
            }
            .foregroundStyle(selected ? GuezPalette.cream : GuezPalette.muted)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(selected ? GuezPalette.surface : (hover.isHovering ? GuezPalette.surface2.opacity(0.6) : Color.clear))
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(selected ? GuezPalette.coral : Color.clear)
                    .frame(width: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
    }
}

private struct SettingsRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(.rubik(12, .regular))
                .foregroundStyle(GuezPalette.cream)
            Spacer(minLength: 12)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(minHeight: 42)
    }
}

private struct RowDivider: View {
    var body: some View {
        GuezHairline()
            .padding(.horizontal, 14)
    }
}

private struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            content()
        }
    }
}

private struct GuezField: View {
    let placeholder: String
    @Binding var text: String
    var secure: Bool = true

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(.rubik(11.5, .regular))
        .foregroundStyle(GuezPalette.cream)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(GuezPalette.surface2)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
    }
}

private struct LabeledFieldRow: View {
    var secure: Bool = true
    let label: String
    let placeholder: String
    @Binding var text: String
    var hint: String? = nil
    var linkTitle: String? = nil
    var linkURL: URL? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.rubik(11, .regular))
                .foregroundStyle(GuezPalette.muted)
            GuezField(placeholder: placeholder, text: $text, secure: secure)
            if hint != nil || linkURL != nil {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let hint {
                        Text(hint)
                            .font(.rubik(10.5, .regular))
                            .foregroundStyle(GuezPalette.faint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let linkTitle, let linkURL {
                        InlineLinkButton(title: linkTitle) {
                            NSWorkspace.shared.open(linkURL)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct InlineLinkButton: View {
    let title: String
    var color: Color = GuezPalette.coral
    var disabled: Bool = false
    let action: () -> Void
    @StateObject private var hover = HoverFlag()

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.rubik(11.5, .medium))
                .foregroundStyle(disabled ? GuezPalette.faint : (hover.isHovering ? GuezPalette.cream : color))
                .underline(hover.isHovering && !disabled, color: GuezPalette.coral)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hover.isHovering = $0 }
    }
}

private struct ToggleSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(GuezPalette.coral)
    }
}

// MARK: - Plans

private final class DraggingState: ObservableObject {
    @Published var id: ProviderID?
}

private struct ProvidersSettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var dragging = DraggingState()

    var body: some View {
        SettingsPage {
            GuezSection(title: T("Aperçu", "Preview")) {
                BarPreview(store: store)
                    .padding(14)
            }

            GuezSection(title: T("Fournisseurs affichés", "Displayed providers")) {
                VStack(spacing: 0) {
                    ForEach(Array(store.config.providers.enumerated()), id: \.element.id) { index, provider in
                        ProviderConfigRow(
                            provider: binding(for: provider.id),
                            draggingID: $dragging.id,
                            onMove: { source, target in store.moveProvider(source, to: target) }
                        )
                        if index < store.config.providers.count - 1 {
                            RowDivider()
                        }
                    }
                }
            }

            GuezSection(title: T("Barre des menus", "Menu bar")) {
                SettingsRow(title: T("Affichage dans la barre", "Bar display")) {
                    TextChoicePicker(
                        options: DisplayMode.allCases,
                        label: { $0.label },
                        selection: $store.config.displayMode
                    )
                }
                RowDivider()
                SettingsRow(title: T("Séparateur", "Separator")) {
                    TextChoicePicker(
                        options: SeparatorStyle.allCases,
                        label: { $0.label },
                        selection: $store.config.separator
                    )
                }
                RowDivider()
                SettingsRow(title: T("Barre compacte", "Compact bar")) {
                    TextChoicePicker(
                        options: CompactBarMode.allCases,
                        label: { $0.label },
                        selection: Binding(
                            get: { store.config.resolvedCompactBar },
                            set: { store.config.compactBar = $0 }
                        )
                    )
                }
            }

            GuezSection(title: T("Filtre de la barre", "Bar filter")) {
                SettingsRow(title: T("N'afficher que les fournisseurs sous un seuil", "Show only providers below a threshold")) {
                    ToggleSwitch(isOn: $store.config.filterEnabled)
                }
                RowDivider()
                SettingsRow(title: T("Seuil de reste", "Remaining threshold")) {
                    HStack(spacing: 10) {
                        Slider(
                            value: Binding(
                                get: { Double(store.config.filterMaxRemaining) },
                                set: { store.config.filterMaxRemaining = Int($0) }
                            ),
                            in: 5...95,
                            step: 5
                        )
                        .frame(width: 180)
                        .tint(GuezPalette.coral)
                        Text("\(store.config.filterMaxRemaining) %")
                            .font(.rubik(12, .semibold))
                            .foregroundStyle(GuezPalette.cream)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .disabled(!store.config.filterEnabled)
                .opacity(store.config.filterEnabled ? 1 : 0.45)
                RowDivider()
                SettingsRow(title: T("Afficher les fournisseurs en erreur avec ?", "Show failed providers with ?")) {
                    ToggleSwitch(isOn: $store.config.showErrorInBar)
                }
            }

            GuezSection(title: "OpenCode Go") {
                SettingsRow(title: T("Fenêtre suivie dans la barre", "Window tracked in bar")) {
                    Picker("", selection: $store.config.goWindow) {
                        ForEach(GoWindow.allCases) { window in
                            Text(window.label).tag(window)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 200)
                }
            }
        }
    }

    private func binding(for id: ProviderID) -> Binding<ProviderConfig> {
        Binding(
            get: {
                store.config.providers.first(where: { $0.id == id })
                    ?? ProviderConfig(id: id, enabled: false, badge: id.defaultBadge)
            },
            set: { newValue in
                guard let index = store.config.providers.firstIndex(where: { $0.id == id }) else { return }
                store.config.providers[index] = newValue
            }
        )
    }
}

private struct ProviderConfigRow: View {
    @Binding var provider: ProviderConfig
    @Binding var draggingID: ProviderID?
    let onMove: (ProviderID, ProviderID) -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProviderIcon(
                provider: provider.id,
                size: 18,
                color: provider.enabled ? GuezPalette.cream : GuezPalette.faint
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(provider.id.displayName)
                    .font(.rubik(12.5, .medium))
                    .foregroundStyle(provider.enabled ? GuezPalette.cream : GuezPalette.muted)
                Text(provider.id.shortDescription)
                    .font(.rubik(11, .regular))
                    .foregroundStyle(GuezPalette.muted)
            }
            Spacer(minLength: 10)
            TextField("", text: Binding(
                get: { provider.badge },
                set: { provider.badge = String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4)) }
            ))
            .textFieldStyle(.plain)
            .font(.rubik(11, .semibold))
            .foregroundStyle(provider.enabled ? GuezPalette.cream : GuezPalette.muted)
            .multilineTextAlignment(.center)
            .frame(width: 42, height: 24)
            .background(GuezPalette.surface2)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
            .help(T("Sigle affiché dans la barre", "Badge shown in the bar"))
            ToggleSwitch(isOn: $provider.enabled)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(GuezPalette.faint)
                .padding(.leading, 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .opacity(draggingID == provider.id ? 0.4 : 1)
        .contentShape(Rectangle())
        .onDrag {
            draggingID = provider.id
            return NSItemProvider(object: provider.id.rawValue as NSString)
        }
        .onDrop(
            of: [UTType.text],
            delegate: ProviderDropDelegate(target: provider.id, draggingID: $draggingID, onMove: onMove)
        )
    }
}

private struct ProviderDropDelegate: DropDelegate {
    let target: ProviderID
    @Binding var draggingID: ProviderID?
    let onMove: (ProviderID, ProviderID) -> Void

    func dropEntered(info: DropInfo) {
        guard let source = draggingID, source != target else { return }
        onMove(source, target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}

struct BarPreview: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let snapshot = store.menuBarSnapshot
        HStack(spacing: 0) {
            if snapshot.segments.isEmpty {
                Text("…")
                    .font(.rubik(13.5, .extraBold))
                    .foregroundStyle(GuezPalette.unknown)
            } else {
                ForEach(Array(snapshot.segments.enumerated()), id: \.offset) { index, segment in
                    if index > 0 {
                        Text(snapshot.separator.text)
                            .font(.rubik(13.5, .regular))
                            .foregroundStyle(GuezPalette.muted)
                    }
                    if let provider = segment.provider {
                        ProviderIcon(provider: provider, size: 16, color: Color(hex: snapshot.colorHex(for: segment.level)))
                            .padding(.trailing, 4)
                    }
                    Text(segment.text)
                        .font(.rubik(13.5, .extraBold))
                        .foregroundStyle(Color(hex: snapshot.colorHex(for: segment.level)))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .center)
        .background(GuezPalette.background)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
    }
}

// MARK: - Colors

private struct ColorsSettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared

    private var warningBinding: Binding<Double> {
        Binding(
            get: { Double(store.config.warningThreshold) },
            set: { newValue in
                let lowerBound = store.config.criticalThreshold + 5
                store.config.warningThreshold = min(100, max(lowerBound, Int(newValue)))
            }
        )
    }

    private var criticalBinding: Binding<Double> {
        Binding(
            get: { Double(store.config.criticalThreshold) },
            set: { newValue in
                let upperBound = store.config.warningThreshold - 5
                store.config.criticalThreshold = max(0, min(upperBound, Int(newValue)))
            }
        )
    }

    private var palette: PalettePreset {
        PalettePreset.current(
            ok: store.config.okColorHex,
            warning: store.config.warningColorHex,
            critical: store.config.criticalColorHex
        )
    }

    private var paletteOptions: [PalettePreset] {
        palette == .personnalisee ? [.guez, .daltonien, .personnalisee] : [.guez, .daltonien]
    }

    private var paletteBinding: Binding<PalettePreset> {
        Binding(
            get: { palette },
            set: { newValue in
                switch newValue {
                case .guez:
                    store.config.okColorHex = PalettePreset.guezColors.ok
                    store.config.warningColorHex = PalettePreset.guezColors.warning
                    store.config.criticalColorHex = PalettePreset.guezColors.critical
                case .daltonien:
                    store.config.okColorHex = PalettePreset.daltonienColors.ok
                    store.config.warningColorHex = PalettePreset.daltonienColors.warning
                    store.config.criticalColorHex = PalettePreset.daltonienColors.critical
                case .personnalisee:
                    break
                }
            }
        )
    }

    private func colorBinding(_ keyPath: WritableKeyPath<AppConfig, String>) -> Binding<Color> {
        Binding(
            get: { Color(hex: store.config[keyPath: keyPath]) },
            set: { store.config[keyPath: keyPath] = $0.hexString }
        )
    }

    private var sampleSegments: [BarSegment] {
        [
            BarSegment(provider: .openCodeGo, text: "\(store.config.warningThreshold - 2)%", level: .warning),
            BarSegment(provider: .routerPlus, text: "\(store.config.criticalThreshold - 5)%", level: .critical),
            BarSegment(provider: .openRouter, text: "62%", level: .ok),
            BarSegment(provider: .grokUltra, text: "?", level: .unknown)
        ]
    }

    var body: some View {
        SettingsPage {
            GuezSection(title: T("Seuils", "Thresholds")) {
                SettingsRow(title: T("Alerte", "Warning")) {
                    HStack(spacing: 10) {
                        Slider(value: warningBinding, in: 10...100, step: 5)
                            .frame(width: 180)
                            .tint(GuezPalette.coral)
                        Text("\(store.config.warningThreshold) %")
                            .font(.rubik(12, .semibold))
                            .foregroundStyle(GuezPalette.cream)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                RowDivider()
                SettingsRow(title: T("Critique", "Critical")) {
                    HStack(spacing: 10) {
                        Slider(value: criticalBinding, in: 0...95, step: 5)
                            .frame(width: 180)
                            .tint(GuezPalette.coral)
                        Text("\(store.config.criticalThreshold) %")
                            .font(.rubik(12, .semibold))
                            .foregroundStyle(GuezPalette.cream)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }

            GuezSection(title: T("Couleurs", "Colors")) {
                SettingsRow(title: T("Palette", "Palette")) {
                    TextChoicePicker(
                        options: paletteOptions,
                        label: { $0.label },
                        selection: paletteBinding
                    )
                }
                RowDivider()
                SettingsRow(title: T("Fournisseur sain", "Healthy provider")) {
                    HStack(spacing: 8) {
                        Text(store.config.okColorHex)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                        ColorPicker("", selection: colorBinding(\.okColorHex), supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                RowDivider()
                SettingsRow(title: T("Fournisseur en alerte", "Warning provider")) {
                    HStack(spacing: 8) {
                        Text(store.config.warningColorHex)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                        ColorPicker("", selection: colorBinding(\.warningColorHex), supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                RowDivider()
                SettingsRow(title: T("Fournisseur critique", "Critical provider")) {
                    HStack(spacing: 8) {
                        Text(store.config.criticalColorHex)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                        ColorPicker("", selection: colorBinding(\.criticalColorHex), supportsOpacity: false)
                            .labelsHidden()
                    }
                }
            }

            GuezSection(title: T("Aperçu des couleurs", "Color preview")) {
                HStack(spacing: 0) {
                    ForEach(Array(sampleSegments.enumerated()), id: \.offset) { index, segment in
                        if index > 0 {
                            Text(store.config.separator.text)
                                .font(.rubik(13.5, .regular))
                                .foregroundStyle(GuezPalette.muted)
                        }
                        if let provider = segment.provider {
                            ProviderIcon(provider: provider, size: 16, color: store.config.color(for: segment.level))
                                .padding(.trailing, 4)
                        }
                        Text(segment.text)
                            .font(.rubik(13.5, .extraBold))
                            .foregroundStyle(store.config.color(for: segment.level))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }
}

// MARK: - Accounts

private struct ProviderStatusRow: View {
    let provider: ProviderID
    let ready: Bool
    @ObservedObject private var l10n = L10n.shared

    private var statusText: String {
        provider.statusText(ready: ready)
    }

    var body: some View {
        HStack(spacing: 7) {
            ProviderIcon(provider: provider, size: 14, color: ready ? GuezPalette.ok : GuezPalette.faint)
            Text(provider.displayName)
                .font(.rubik(11.5, .medium))
                .foregroundStyle(GuezPalette.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Text(statusText)
                .font(.rubik(10.5, .regular))
                .foregroundStyle(ready ? GuezPalette.ok : GuezPalette.muted)
                .lineLimit(1)
            Image(systemName: ready ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ready ? GuezPalette.ok : GuezPalette.faint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }
}

private struct CLIPathRow: View {
    let title: String
    let path: String?
    let hasOverride: Bool
    let onPick: () -> Void
    let onReset: () -> Void
    let onRedetect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: path == nil ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(path == nil ? GuezPalette.coral : GuezPalette.ok)
                Text(title)
                    .font(.rubik(12, .semibold))
                    .foregroundStyle(GuezPalette.cream)
                Spacer(minLength: 8)
                Text(path == nil ? T("Non détecté", "Not detected") : T("Détecté automatiquement", "Detected automatically"))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(path == nil ? GuezPalette.muted : GuezPalette.ok)
            }
            if let path {
                Text(Formatting.shortPath(path))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(GuezPalette.faint)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path)
            } else {
                Text(T("Installez \(title) sur ce Mac, puis cliquez sur Rechercher. Vous pouvez aussi choisir le fichier manuellement.",
                       "Install \(title) on this Mac, then click Search. You can also choose the file manually."))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(GuezPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 14) {
                if path == nil {
                    InlineLinkButton(title: T("Rechercher", "Search"), action: onRedetect)
                }
                InlineLinkButton(title: path == nil ? T("Choisir le fichier…", "Choose file…") : T("Modifier…", "Change…"),
                                 color: path == nil ? GuezPalette.coral : GuezPalette.muted,
                                 action: onPick)
                if hasOverride {
                    InlineLinkButton(title: T("Revenir à la détection automatique", "Use automatic detection"),
                                     color: GuezPalette.muted, action: onReset)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct TestRow: View {
    let provider: ProviderID
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared

    private var isTesting: Bool { store.testingProviders.contains(provider) }

    var body: some View {
        HStack(spacing: 10) {
            InlineLinkButton(title: isTesting ? T("Test en cours…", "Testing…") : T("Tester la connexion", "Test connection"),
                             disabled: isTesting) {
                Task { await store.testProvider(provider) }
            }
            Spacer(minLength: 10)
            if let result = store.testResults[provider] {
                Text(result)
                    .font(.rubik(11, .regular))
                    .foregroundStyle(result == T("Connexion OK", "Connection OK") ? GuezPalette.ok : GuezPalette.critical)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private final class ProviderAccountUIState: ObservableObject {
    @Published var bridgeError: String?
}

private struct ProviderAccountSection: View {
    let provider: ProviderID
    @ObservedObject var store: UsageStore
    @ObservedObject var credentials: CredentialsStore
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var ui = ProviderAccountUIState()

    private var cliPath: String? {
        switch provider {
        case .openCodeGo: return store.openCodeCLIPath
        case .grokUltra: return store.grokCLIPath
        case .antigravity: return store.antigravityCLIPath
        case .codex: return store.codexCLIPath
        case .copilotCLI: return store.copilotCLIPath
        case .cursorCLI: return store.cursorCLIPath
        case .amp: return store.ampCLIPath
        case .kiro: return store.kiroCLIPath
        default: return nil
        }
    }

    private var hasOverride: Bool {
        switch provider {
        case .openCodeGo: return store.config.openCodeCLIPath != nil
        case .grokUltra: return store.config.grokCLIPath != nil
        case .antigravity: return store.config.antigravityCLIPath != nil
        case .codex: return store.config.codexCLIPath != nil
        case .copilotCLI: return store.config.copilotCLIPath != nil
        case .cursorCLI: return store.config.cursorCLIPath != nil
        case .amp: return store.config.ampCLIPath != nil
        case .kiro: return store.config.kiroCLIPath != nil
        default: return false
        }
    }

    private func pickExecutable() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.title = T("Choisir le fichier", "Choose file")
        if panel.runModal() == .OK, let url = panel.url {
            switch provider {
            case .openCodeGo: store.config.openCodeCLIPath = url.path
            case .grokUltra: store.config.grokCLIPath = url.path
            case .antigravity: store.config.antigravityCLIPath = url.path
            case .codex: store.config.codexCLIPath = url.path
            case .copilotCLI: store.config.copilotCLIPath = url.path
            case .cursorCLI: store.config.cursorCLIPath = url.path
            case .amp: store.config.ampCLIPath = url.path
            case .kiro: store.config.kiroCLIPath = url.path
            default: break
            }
        }
    }

    private func resetPath() {
        switch provider {
        case .openCodeGo: store.config.openCodeCLIPath = nil
        case .grokUltra: store.config.grokCLIPath = nil
        case .antigravity: store.config.antigravityCLIPath = nil
        case .codex: store.config.codexCLIPath = nil
        case .copilotCLI: store.config.copilotCLIPath = nil
        case .cursorCLI: store.config.cursorCLIPath = nil
        case .amp: store.config.ampCLIPath = nil
        case .kiro: store.config.kiroCLIPath = nil
        default: break
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { store.config.providers.first(where: { $0.id == provider })?.enabled ?? false },
            set: { newValue in
                if let index = store.config.providers.firstIndex(where: { $0.id == provider }) {
                    store.config.providers[index].enabled = newValue
                }
            }
        )
    }

    private var statuslineBridgeBinding: Binding<Bool> {
        Binding(
            get: { store.config.resolvedClaudeCodeStatuslineBridge },
            set: { newValue in
                do {
                    if newValue {
                        try ClaudeStatuslineBridge.install()
                    } else {
                        try ClaudeStatuslineBridge.uninstall()
                    }
                    store.config.claudeCodeStatuslineBridge = newValue
                    if newValue { store.enableProvider(.claudeCode) }
                    ui.bridgeError = nil
                } catch {
                    ui.bridgeError = ProviderFetcher.friendlyMessage(error)
                    store.config.claudeCodeStatuslineBridge = false
                }
            }
        )
    }

    private var claudeOAuthBinding: Binding<Bool> {
        Binding(
            get: { store.config.resolvedClaudeCodeOAuth },
            set: { newValue in
                store.config.claudeCodeOAuthEnabled = newValue
                if newValue { store.enableProvider(.claudeCode) }
            }
        )
    }

    private var localSourceOptions: some View {
        Group {
            if provider == .claudeCode {
                SettingsRow(title: T("Pont statusline", "Statusline bridge")) {
                    ToggleSwitch(isOn: statuslineBridgeBinding)
                }
                RowDivider()
                Text(T("Installe un pont dans ~/.claude/settings.json (sauvegarde avant modification) pour lire les limites 5 h et semaine sans clé. La statusline précédente est conservée.",
                       "Installs a bridge in ~/.claude/settings.json (backed up before editing) to read 5 h and week limits without a key. Any previous statusline is preserved."))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(GuezPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                if let bridgeError = ui.bridgeError {
                    RowDivider()
                    Text(bridgeError)
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                RowDivider()
                SettingsRow(title: T("Lire aussi le jeton OAuth", "Also read OAuth token")) {
                    ToggleSwitch(isOn: claudeOAuthBinding)
                }
                RowDivider()
                Text(T("Lecture seule du trousseau Claude Code ou de ~/.claude/.credentials.json. Le jeton n'est jamais rafraîchi ni enregistré par guez.",
                       "Read-only access to the Claude Code Keychain item or ~/.claude/.credentials.json. The token is never refreshed or stored by guez."))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(GuezPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            } else if provider == .gemini {
                Text(T("Lit ~/.gemini/oauth_creds.json en lecture seule, sans rafraîchir le jeton. Les quotas OAuth Gemini CLI sont réservés aux comptes Workspace.",
                       "Reads ~/.gemini/oauth_creds.json in read-only mode without refreshing the token. Gemini CLI OAuth quotas are limited to Workspace accounts."))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(GuezPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
        }
    }

    private func keyBinding(_ key: SecretKey) -> Binding<String> {
        Binding(
            get: { credentials.credentials.value(for: key) },
            set: { newValue in
                credentials.credentials.set(newValue, for: key)
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    store.enableProvider(key.provider)
                }
            }
        )
    }

    private func environmentBinding(_ key: SecretKey) -> Binding<String> {
        Binding(
            get: { credentials.environment.name(for: key) },
            set: { newValue in
                credentials.environment.setName(newValue, for: key)
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    store.enableProvider(key.provider)
                }
            }
        )
    }

    private func commandBinding(_ key: SecretKey) -> Binding<String> {
        Binding(
            get: { credentials.commands.value(for: key) },
            set: { newValue in
                credentials.commands.set(newValue, for: key)
                if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    store.enableProvider(key.provider)
                }
            }
        )
    }

    @ViewBuilder
    private func keyField(_ spec: ProviderKeySpec) -> some View {
        switch credentials.storageMode {
        case .keychain:
            LabeledFieldRow(
                label: spec.label,
                placeholder: spec.placeholder,
                text: keyBinding(spec.key),
                hint: spec.hint,
                linkTitle: spec.linkTitle,
                linkURL: spec.linkURL
            )
        case .environment:
            LabeledFieldRow(
                secure: false,
                label: T("Variable : \(spec.label)", "\(spec.label) variable"),
                placeholder: spec.key.defaultEnvironmentName,
                text: environmentBinding(spec.key)
            )
        case .command:
            LabeledFieldRow(
                secure: false,
                label: T("Commande : \(spec.label)", "\(spec.label) command"),
                placeholder: spec.commandPlaceholder,
                text: commandBinding(spec.key)
            )
        }
    }

    var body: some View {
        GuezSection(title: provider.displayName) {
            if provider.isCLIProvider {
                SettingsRow(title: T("Activé", "Enabled")) {
                    ToggleSwitch(isOn: enabledBinding)
                }
                RowDivider()
                CLIPathRow(
                    title: provider.displayName,
                    path: cliPath,
                    hasOverride: hasOverride,
                    onPick: pickExecutable,
                    onReset: resetPath,
                    onRedetect: { store.redetectCLIs() }
                )
                RowDivider()
                TestRow(provider: provider, store: store)
            } else if provider.isLocalSourceProvider {
                SettingsRow(title: T("Activé", "Enabled")) {
                    ToggleSwitch(isOn: enabledBinding)
                }
                RowDivider()
                localSourceOptions
                RowDivider()
                TestRow(provider: provider, store: store)
            } else {
                if provider == .routerPlus {
                    SettingsRow(title: T("Formule", "Plan")) {
                        Picker("", selection: $store.config.routerPlusPlan) {
                            ForEach(RouterPlusPlan.allCases) { plan in
                                Text(plan.settingsLabel).tag(plan)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 180)
                    }
                    RowDivider()
                    SettingsRow(title: T("Début du cycle", "Cycle start day")) {
                        HStack(spacing: 10) {
                            Slider(
                                value: Binding(
                                    get: { Double(store.config.routerPlusCycleDay) },
                                    set: { store.config.routerPlusCycleDay = Int($0) }
                                ),
                                in: 1...28,
                                step: 1
                            )
                            .frame(width: 180)
                            .tint(GuezPalette.coral)
                            Text(T("le \(Formatting.ordinalDay(store.config.routerPlusCycleDay))",
                                   "the \(Formatting.ordinalDay(store.config.routerPlusCycleDay))"))
                                .font(.rubik(12, .semibold))
                                .foregroundStyle(GuezPalette.cream)
                                .frame(width: 64, alignment: .trailing)
                        }
                    }
                    RowDivider()
                }
                ForEach(Array(provider.keySpecs.enumerated()), id: \.element.key) { index, spec in
                    if index > 0 { RowDivider() }
                    keyField(spec)
                }
                RowDivider()
                TestRow(provider: provider, store: store)
            }
        }
    }
}

private final class AccountsUIState: ObservableObject {
    @Published var showAdvanced = false
    @Published var showClearConfirm = false
}

private struct AccountsSettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var credentials: CredentialsStore
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var ui = AccountsUIState()

    private var storageModeBinding: Binding<SecretStorageMode> {
        Binding(
            get: { credentials.storageMode },
            set: { credentials.storageMode = $0 }
        )
    }

    private var advancedExpanded: Bool {
        ui.showAdvanced || credentials.storageMode != .keychain
    }

    private var readyCount: Int {
        ProviderID.allCases.filter { store.isProviderReady($0) }.count
    }

    private var summaryTitle: String {
        if readyCount == ProviderID.allCases.count { return T("Tout est prêt", "All set") }
        if readyCount == 0 { return T("À configurer", "Set up needed") }
        return T("\(readyCount) fournisseurs sur \(ProviderID.allCases.count) prêts",
                 "\(readyCount) of \(ProviderID.allCases.count) providers ready")
    }

    private var isTestingAny: Bool { !store.testingProviders.isEmpty }

    private var storageDescription: String {
        switch credentials.storageMode {
        case .keychain:
            return T("Les clés sont conservées dans le Trousseau macOS, accessibles uniquement par guez. Aucun fichier en clair.",
                     "Keys are stored in the macOS Keychain and accessible only by guez. No plaintext file.")
        case .environment:
            return T("Les clés sont lues dans les variables d'environnement du processus. Pour une app lancée depuis le Finder, définissez-les avec launchctl setenv ou lancez l'app depuis un terminal.",
                     "Keys are read from the process environment variables. For an app launched from Finder, set them with launchctl setenv or launch the app from a terminal.")
        case .command:
            return T("Les clés ne sont pas stockées par guez. Chaque commande doit afficher la clé sur la sortie standard.",
                     "Keys are not stored by guez. Each command must print the key to standard output.")
        }
    }

    var body: some View {
        SettingsPage {
            GuezSection(title: T("État des connexions", "Connection status")) {
                HStack(spacing: 10) {
                    Text(summaryTitle)
                        .font(.rubik(12.5, .semibold))
                        .foregroundStyle(GuezPalette.cream)
                    Spacer(minLength: 8)
                    InlineLinkButton(title: isTestingAny ? T("Test en cours…", "Testing…") : T("Tout tester", "Test all"),
                                     disabled: isTestingAny) {
                        Task { await store.testAllProviders() }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                RowDivider()
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 0),
                    GridItem(.flexible(), spacing: 0)
                ], spacing: 0) {
                    ForEach(ProviderID.allCases) { id in
                        ProviderStatusRow(provider: id, ready: store.isProviderReady(id))
                    }
                }
            }

            GuezSection(title: T("Stockage sécurisé", "Secure storage")) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(GuezPalette.ok)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("Vos clés restent sur ce Mac.", "Your keys stay on this Mac."))
                            .font(.rubik(12, .semibold))
                            .foregroundStyle(GuezPalette.cream)
                        Text(T("Elles sont protégées par macOS et ne sont envoyées qu'aux services concernés.",
                               "They are protected by macOS and only sent to the relevant services."))
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                RowDivider()
                Button {
                    ui.showAdvanced.toggle()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: advancedExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(GuezPalette.muted)
                        Text(T("Options avancées", "Advanced options"))
                            .font(.rubik(11.5, .medium))
                            .foregroundStyle(GuezPalette.muted)
                        Spacer(minLength: 8)
                        if credentials.storageMode != .keychain {
                            Text(credentials.storageMode.label)
                                .font(.rubik(11, .regular))
                                .foregroundStyle(GuezPalette.coral)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if advancedExpanded {
                    RowDivider()
                    SettingsRow(title: T("Mode de stockage", "Storage mode")) {
                        TextChoicePicker(
                            options: SecretStorageMode.allCases,
                            label: { $0.label },
                            selection: storageModeBinding
                        )
                    }
                    RowDivider()
                    Text(storageDescription)
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    if credentials.storageMode == .command {
                        RowDivider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T("Exemples de commandes", "Command examples"))
                                .font(.rubik(10.5, .semibold))
                                .foregroundStyle(GuezPalette.cream)
                            Text(T("1Password : op read \"op://Private/OpenRouter/credential\"",
                                   "1Password: op read \"op://Private/OpenRouter/credential\""))
                            Text(T("Bitwarden : bw get password \"OpenRouter\"",
                                   "Bitwarden: bw get password \"OpenRouter\""))
                            Text(T("pass : pass show openrouter/api-key",
                                   "pass: pass show openrouter/api-key"))
                            Text(T("Trousseau macOS : security find-generic-password -s openrouter -w",
                                   "macOS Keychain: security find-generic-password -s openrouter -w"))
                            Text(T("Variable : printenv OPENROUTER_API_KEY",
                                   "Variable: printenv OPENROUTER_API_KEY"))
                        }
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(GuezPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    if let warning = credentials.storageWarning {
                        RowDivider()
                        Text(warning)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.critical)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                    if let status = credentials.status {
                        RowDivider()
                        Text(status)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                    RowDivider()
                    HStack(spacing: 12) {
                        InlineLinkButton(title: T("Effacer les clés et réglages", "Clear keys and settings")) {
                            ui.showClearConfirm = true
                        }
                        Spacer(minLength: 10)
                        if credentials.storageMode != .keychain {
                            InlineLinkButton(title: T("Recharger les clés", "Reload keys"), color: GuezPalette.muted) {
                                Task {
                                    await credentials.reloadKeys()
                                    store.refreshAll()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }

            ForEach(ProviderCategory.allCases, id: \.self) { category in
                let providers = ProviderID.allCases.filter { $0.category == category }
                if !providers.isEmpty {
                    Text(category.title)
                        .font(.rubik(11, .semibold))
                        .foregroundStyle(GuezPalette.muted)
                        .padding(.top, 4)
                    ForEach(providers) { id in
                        ProviderAccountSection(provider: id, store: store, credentials: credentials)
                    }
                }
            }
        }
        .alert(T("Effacer toutes les clés ?", "Clear all keys?"), isPresented: $ui.showClearConfirm) {
            Button(T("Annuler", "Cancel"), role: .cancel) {}
            Button(T("Effacer", "Clear"), role: .destructive) {
                credentials.clearAllSecrets()
            }
        } message: {
            Text(T("Les clés enregistrées sur ce Mac seront supprimées. Cette action est définitive.",
                   "Keys saved on this Mac will be removed. This cannot be undone."))
        }
    }
}

// MARK: - General

private final class ResetAlertState: ObservableObject {
    @Published var showResetAlert = false
}

private struct ResetSettingsLink: View {
    @ObservedObject private var l10n = L10n.shared
    let action: () -> Void
    @StateObject private var hover = HoverFlag()

    var body: some View {
        Button(action: action) {
            Text(T("Réinitialiser les réglages", "Reset settings"))
                .font(.rubik(11.5, .medium))
                .foregroundStyle(hover.isHovering ? GuezPalette.coral : GuezPalette.muted)
                .underline(hover.isHovering, color: GuezPalette.coral)
                .padding(.vertical, 6)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .center)
        .onHover { hover.isHovering = $0 }
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var alertState = ResetAlertState()

    private let refreshChoices = [1, 2, 5, 10, 15, 30]

    var body: some View {
        SettingsPage {
            GuezSection(title: T("Actualisation", "Refresh")) {
                SettingsRow(title: T("Intervalle d'actualisation", "Refresh interval")) {
                    Picker("", selection: $store.config.refreshMinutes) {
                        ForEach(refreshChoices, id: \.self) { minutes in
                            Text(minutes == 1 ? T("1 minute", "1 minute") : T("\(minutes) minutes", "\(minutes) minutes")).tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
                RowDivider()
                SettingsRow(title: T("Dernière actualisation", "Last refresh")) {
                    Text(lastUpdateText)
                        .font(.rubik(12, .regular))
                        .foregroundStyle(GuezPalette.muted)
                }
            }

            GuezSection(title: T("Démarrage", "Startup")) {
                SettingsRow(title: T("Ouvrir à la connexion", "Open at login")) {
                    ToggleSwitch(isOn: Binding(
                        get: { store.launchAtLogin },
                        set: { store.setLaunchAtLogin($0) }
                    ))
                }
                if let error = store.loginItemError {
                    RowDivider()
                    Text(error)
                        .font(.rubik(11, .regular))
                        .foregroundStyle(GuezPalette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
            }

            GuezSection(title: T("Langue", "Language")) {
                SettingsRow(title: T("Langue de l'interface", "Interface language")) {
                    TextChoicePicker(
                        options: AppLanguage.allCases,
                        label: { $0.label },
                        selection: Binding(
                            get: { store.config.resolvedLanguage },
                            set: { store.config.language = $0 }
                        )
                    )
                }
            }

            GuezSection(title: T("À propos", "About")) {
                SettingsRow(title: "Version") {
                    Text(AppIdentity.version)
                        .font(.rubik(12, .regular))
                        .foregroundStyle(GuezPalette.muted)
                }
            }

            ResetSettingsLink {
                alertState.showResetAlert = true
            }
        }
        .alert(T("Réinitialiser les réglages ?", "Reset settings?"), isPresented: $alertState.showResetAlert) {
            Button(T("Annuler", "Cancel"), role: .cancel) { }
            Button(T("Réinitialiser", "Reset"), role: .destructive) { store.resetConfig() }
        } message: {
            Text(T("Les fournisseurs, filtres, couleurs et options reviennent aux valeurs par défaut. Les clés et réglages de comptes sont conservés.",
                   "Plans, filters, colors and options return to defaults. Saved keys and account settings are kept."))
        }
    }

    private var lastUpdateText: String {
        if store.isRefreshing { return T("En cours…", "In progress…") }
        guard let last = store.lastRefreshFinished ?? store.latestDataDate else { return T("Jamais", "Never") }
        return Formatting.updatedText(last)
    }
}
