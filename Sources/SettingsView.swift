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
        case .providers: return T("Forfaits", "Plans")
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
                    SidebarTabRow(tab: tab, selected: selection.tab == tab) {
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

// MARK: - Navigation et mise en page

private struct SidebarTabRow: View {
    let tab: SettingsTab
    let selected: Bool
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

private struct GuezTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        SecureField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.rubik(12, .regular))
            .foregroundStyle(GuezPalette.cream)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(GuezPalette.surface2)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
    }
}

private struct FieldRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.rubik(11, .regular))
                .foregroundStyle(GuezPalette.muted)
            GuezTextField(placeholder: placeholder, text: $text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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

// MARK: - Forfaits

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

            GuezSection(title: T("Forfaits affichés", "Displayed plans")) {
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
                SettingsRow(title: T("N'afficher que les forfaits sous un seuil", "Show only plans below a threshold")) {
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
                SettingsRow(title: T("Afficher les forfaits en erreur avec ?", "Show failed plans with ?")) {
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

// MARK: - Couleurs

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
                SettingsRow(title: T("Forfait sain", "Healthy plan")) {
                    HStack(spacing: 8) {
                        Text(store.config.okColorHex)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                        ColorPicker("", selection: colorBinding(\.okColorHex), supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                RowDivider()
                SettingsRow(title: T("Forfait en alerte", "Warning plan")) {
                    HStack(spacing: 8) {
                        Text(store.config.warningColorHex)
                            .font(.rubik(11, .regular))
                            .foregroundStyle(GuezPalette.muted)
                        ColorPicker("", selection: colorBinding(\.warningColorHex), supportsOpacity: false)
                            .labelsHidden()
                    }
                }
                RowDivider()
                SettingsRow(title: T("Forfait critique", "Critical plan")) {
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

// MARK: - Comptes

private struct GuezPlainTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.rubik(11.5, .regular))
            .foregroundStyle(GuezPalette.cream)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(GuezPalette.surface2)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
    }
}

private struct CommandFieldRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.rubik(11, .regular))
                .foregroundStyle(GuezPalette.muted)
            GuezPlainTextField(placeholder: placeholder, text: $text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct EnvFieldRow: View {
    let label: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.rubik(11, .regular))
                .foregroundStyle(GuezPalette.muted)
            GuezPlainTextField(placeholder: placeholder, text: $text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct CLIPathRow: View {
    let title: String
    let path: String?
    let hasOverride: Bool
    let onPick: () -> Void
    let onReset: () -> Void

    var body: some View {
        SettingsRow(title: title) {
            HStack(spacing: 8) {
                Text(path.map { Formatting.shortPath($0) } ?? T("Introuvable", "Not found"))
                    .font(.rubik(11, .regular))
                    .foregroundStyle(path == nil ? GuezPalette.critical : GuezPalette.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path ?? T("CLI introuvable", "CLI not found"))
                Button(T("Choisir…", "Choose…"), action: onPick)
                    .buttonStyle(.plain)
                    .font(.rubik(11, .medium))
                    .foregroundStyle(GuezPalette.coral)
                if hasOverride {
                    Button("Auto", action: onReset)
                        .buttonStyle(.plain)
                        .font(.rubik(11, .medium))
                        .foregroundStyle(GuezPalette.muted)
                }
            }
        }
    }
}

private struct TestRow: View {
    let provider: ProviderID
    @ObservedObject var store: UsageStore
    @ObservedObject private var l10n = L10n.shared

    private var isTesting: Bool { store.testingProviders.contains(provider) }

    var body: some View {
        HStack(spacing: 10) {
            Button(isTesting ? T("Test en cours…", "Testing…") : T("Tester la connexion", "Test connection")) {
                Task { await store.testProvider(provider) }
            }
            .buttonStyle(.plain)
            .font(.rubik(11.5, .medium))
            .foregroundStyle(isTesting ? GuezPalette.faint : GuezPalette.coral)
            .disabled(isTesting)
            Spacer(minLength: 10)
            if let result = store.testResults[provider] {
                Text(result)
                    .font(.rubik(11, .regular))
                    .foregroundStyle((result == "Connexion OK" || result == "Connection OK") ? GuezPalette.ok : GuezPalette.critical)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private struct AccountsSettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var credentials: CredentialsStore
    @ObservedObject private var l10n = L10n.shared

    private var storageModeBinding: Binding<SecretStorageMode> {
        Binding(
            get: { credentials.storageMode },
            set: { credentials.storageMode = $0 }
        )
    }

    private func pickExecutable(for provider: ProviderID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.title = T("Choisir le binaire", "Choose executable")
        if panel.runModal() == .OK, let url = panel.url {
            switch provider {
            case .openCodeGo: store.config.openCodeCLIPath = url.path
            case .grokUltra: store.config.grokCLIPath = url.path
            default: break
            }
        }
    }

    private func resetPath(for provider: ProviderID) {
        switch provider {
        case .openCodeGo: store.config.openCodeCLIPath = nil
        case .grokUltra: store.config.grokCLIPath = nil
        default: break
        }
    }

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
            GuezSection(title: T("Stockage des clés", "Key storage")) {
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
                    Button(T("Effacer les clés et réglages", "Clear keys and settings")) {
                        credentials.clearAllSecrets()
                    }
                    .buttonStyle(.plain)
                    .font(.rubik(11.5, .medium))
                    .foregroundStyle(GuezPalette.coral)
                    Spacer(minLength: 10)
                    if credentials.storageMode != .keychain {
                        Button(T("Recharger les clés", "Reload keys")) {
                            Task {
                                await credentials.reloadKeys()
                                store.refreshAll()
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.rubik(11.5, .medium))
                        .foregroundStyle(GuezPalette.muted)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }

            GuezSection(title: "OpenCode Go") {
                CLIPathRow(
                    title: "OpenCode CLI",
                    path: store.openCodeCLIPath,
                    hasOverride: store.config.openCodeCLIPath != nil,
                    onPick: { pickExecutable(for: .openCodeGo) },
                    onReset: { resetPath(for: .openCodeGo) }
                )
                RowDivider()
                TestRow(provider: .openCodeGo, store: store)
            }

            GuezSection(title: "Grok Ultra") {
                CLIPathRow(
                    title: "Grok CLI",
                    path: store.grokCLIPath,
                    hasOverride: store.config.grokCLIPath != nil,
                    onPick: { pickExecutable(for: .grokUltra) },
                    onReset: { resetPath(for: .grokUltra) }
                )
                RowDivider()
                TestRow(provider: .grokUltra, store: store)
            }

            GuezSection(title: "RouterPlus Pass") {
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
                SettingsRow(title: T("Jour d'ancrage du cycle", "Cycle anchor day")) {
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
                        Text(T("le \(Formatting.ordinalDay(store.config.routerPlusCycleDay))", "the \(Formatting.ordinalDay(store.config.routerPlusCycleDay))"))
                            .font(.rubik(12, .semibold))
                            .foregroundStyle(GuezPalette.cream)
                            .frame(width: 64, alignment: .trailing)
                    }
                }
                RowDivider()
                switch credentials.storageMode {
                case .keychain:
                    FieldRow(
                        label: T("Clé d'inférence (tm_vk_…, pour le solde)", "Inference key (tm_vk_…, for balance)"),
                        placeholder: "tm_vk_…",
                        text: $credentials.credentials.routerPlusInferenceKey
                    )
                    RowDivider()
                    FieldRow(
                        label: T("Clé management lecture (tm_mk_…)", "Management read key (tm_mk_…)"),
                        placeholder: "tm_mk_…",
                        text: $credentials.credentials.routerPlusManagementKey
                    )
                case .environment:
                    EnvFieldRow(
                        label: T("Variable clé d'inférence", "Inference key variable"),
                        placeholder: "ROUTERPLUS_INFERENCE_KEY",
                        text: $credentials.environment.routerPlusInference
                    )
                    RowDivider()
                    EnvFieldRow(
                        label: T("Variable clé management", "Management key variable"),
                        placeholder: "ROUTERPLUS_MANAGEMENT_KEY",
                        text: $credentials.environment.routerPlusManagement
                    )
                case .command:
                    CommandFieldRow(
                        label: T("Commande clé d'inférence", "Inference key command"),
                        placeholder: "op read \"op://Private/RouterPlus/inference\"",
                        text: $credentials.commands.routerPlusInference
                    )
                    RowDivider()
                    CommandFieldRow(
                        label: T("Commande clé management", "Management key command"),
                        placeholder: "op read \"op://Private/RouterPlus/management\"",
                        text: $credentials.commands.routerPlusManagement
                    )
                }
                RowDivider()
                TestRow(provider: .routerPlus, store: store)
            }

            GuezSection(title: "OpenRouter") {
                switch credentials.storageMode {
                case .keychain:
                    FieldRow(
                        label: T("Clé API OpenRouter (sk-or-v1-…)", "OpenRouter API key (sk-or-v1-…)"),
                        placeholder: "sk-or-v1-…",
                        text: $credentials.credentials.openRouterKey
                    )
                case .environment:
                    EnvFieldRow(
                        label: T("Variable clé OpenRouter", "OpenRouter key variable"),
                        placeholder: "OPENROUTER_API_KEY",
                        text: $credentials.environment.openRouter
                    )
                case .command:
                    CommandFieldRow(
                        label: T("Commande clé OpenRouter", "OpenRouter key command"),
                        placeholder: "op read \"op://Private/OpenRouter/credential\"",
                        text: $credentials.commands.openRouter
                    )
                }
                RowDivider()
                TestRow(provider: .openRouter, store: store)
            }
        }
    }
}

// MARK: - Général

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
            Text(T("Les forfaits, filtres, couleurs et options reviennent aux valeurs par défaut. Les clés et réglages de comptes sont conservés.",
                   "Plans, filters, colors and options return to defaults. Saved keys and account settings are kept."))
        }
    }

    private var lastUpdateText: String {
        if store.isRefreshing { return T("En cours…", "In progress…") }
        guard let last = store.lastRefreshFinished ?? store.latestDataDate else { return T("Jamais", "Never") }
        return Formatting.updatedText(last)
    }
}
