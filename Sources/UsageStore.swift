import Foundation
import Combine
import AppKit
import ServiceManagement

@MainActor
final class UsageStore: ObservableObject {
    @Published var config: AppConfig {
        didSet { configDidChange(from: oldValue) }
    }
    @Published private(set) var readings: [ProviderID: ProviderReading]
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var lastRefreshFinished: Date?
    @Published private(set) var menuBarSnapshot: MenuBarSnapshot
    @Published var launchAtLogin: Bool = false
    @Published var loginItemError: String?
    @Published var testResults: [ProviderID: String] = [:]
    @Published var testingProviders: Set<ProviderID> = []

    let credentials: CredentialsStore
    @Published private(set) var openCodeCLIPath: String?
    @Published private(set) var grokCLIPath: String?
    @Published private(set) var antigravityCLIPath: String?
    @Published private(set) var codexCLIPath: String?
    @Published private(set) var copilotCLIPath: String?
    @Published private(set) var cursorCLIPath: String?
    @Published private(set) var ampCLIPath: String?
    @Published private(set) var kiroCLIPath: String?
    let isDemo: Bool

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var wakeObserver: NSObjectProtocol?
    private var didStart = false
    private var isNormalizing = false
    private var pendingRefresh = false

    init(demo: Bool = false, emptyDemo: Bool = false) {
        self.isDemo = demo
        if demo {
            let demoConfig = DemoData.config
            L10n.shared.set(demoConfig.resolvedLanguage)
            config = demoConfig
            readings = emptyDemo ? [:] : DemoData.readings
            credentials = CredentialsStore(demo: true)
            openCodeCLIPath = emptyDemo ? nil : "/opt/homebrew/bin/opencode-cli"
            grokCLIPath = emptyDemo ? nil : "/opt/homebrew/bin/grok"
            antigravityCLIPath = nil
            codexCLIPath = nil
            copilotCLIPath = nil
            cursorCLIPath = nil
            ampCLIPath = nil
            kiroCLIPath = nil
            lastRefreshFinished = emptyDemo ? nil : DemoData.updatedAt
            launchAtLogin = false
            menuBarSnapshot = MenuBarSnapshot(
                segments: [],
                separator: demoConfig.separator,
                okColorHex: demoConfig.okColorHex,
                warningColorHex: demoConfig.warningColorHex,
                criticalColorHex: demoConfig.criticalColorHex,
                accessibilityLabel: "guez",
                tooltip: "guez"
            )
            rebuildSnapshot()
            return
        }

        let loadedConfig = AppPaths.loadConfig()
        L10n.shared.set(loadedConfig.resolvedLanguage)
        let loadedCache = AppPaths.loadCache()
        config = loadedConfig
        readings = loadedCache
        credentials = CredentialsStore()
        openCodeCLIPath = ExecutableLocator.findOpenCodeCLI(override: loadedConfig.openCodeCLIPath)
        grokCLIPath = ExecutableLocator.findGrokCLI(override: loadedConfig.grokCLIPath)
        antigravityCLIPath = ExecutableLocator.findAntigravityCLI(override: loadedConfig.antigravityCLIPath)
        codexCLIPath = ExecutableLocator.findCodexCLI(override: loadedConfig.codexCLIPath)
        copilotCLIPath = ExecutableLocator.findCopilotCLI(override: loadedConfig.copilotCLIPath)
        cursorCLIPath = ExecutableLocator.findCursorCLI(override: loadedConfig.cursorCLIPath)
        ampCLIPath = ExecutableLocator.findAmpCLI(override: loadedConfig.ampCLIPath)
        kiroCLIPath = ExecutableLocator.findKiroCLI(override: loadedConfig.kiroCLIPath)
        lastRefreshFinished = loadedCache.values.compactMap { $0.updatedAt }.max()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        menuBarSnapshot = MenuBarSnapshot(
            segments: [],
            separator: loadedConfig.separator,
            okColorHex: loadedConfig.okColorHex,
            warningColorHex: loadedConfig.warningColorHex,
            criticalColorHex: loadedConfig.criticalColorHex,
            accessibilityLabel: "guez",
            tooltip: "guez"
        )

        credentials.$changeToken
            .dropFirst()
            .debounce(for: .milliseconds(600), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isDemo else { return }
                self.refreshAll()
            }
            .store(in: &cancellables)

        rebuildSnapshot()
    }

    deinit {
        timer?.invalidate()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
    }

    // MARK: Lifecycle

    func start() {
        guard !didStart, !isDemo else { return }
        didStart = true
        scheduleTimer()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshAll() }
        }
        refreshAll()
    }

    // MARK: Configuration

    private func configDidChange(from old: AppConfig) {
        guard !isNormalizing else { return }
        if config == old { return }

        let normalized = config.normalized()
        if normalized != config {
            isNormalizing = true
            config = normalized
            isNormalizing = false
        }
        let finalConfig = config
        if !isDemo {
            AppPaths.saveConfig(finalConfig)
        }
        L10n.shared.set(finalConfig.resolvedLanguage)

        if old.openCodeCLIPath != finalConfig.openCodeCLIPath {
            openCodeCLIPath = ExecutableLocator.findOpenCodeCLI(override: finalConfig.openCodeCLIPath)
        }
        if old.grokCLIPath != finalConfig.grokCLIPath {
            grokCLIPath = ExecutableLocator.findGrokCLI(override: finalConfig.grokCLIPath)
        }
        if old.antigravityCLIPath != finalConfig.antigravityCLIPath {
            antigravityCLIPath = ExecutableLocator.findAntigravityCLI(override: finalConfig.antigravityCLIPath)
        }
        if old.codexCLIPath != finalConfig.codexCLIPath {
            codexCLIPath = ExecutableLocator.findCodexCLI(override: finalConfig.codexCLIPath)
        }
        if old.copilotCLIPath != finalConfig.copilotCLIPath {
            copilotCLIPath = ExecutableLocator.findCopilotCLI(override: finalConfig.copilotCLIPath)
        }
        if old.cursorCLIPath != finalConfig.cursorCLIPath {
            cursorCLIPath = ExecutableLocator.findCursorCLI(override: finalConfig.cursorCLIPath)
        }
        if old.ampCLIPath != finalConfig.ampCLIPath {
            ampCLIPath = ExecutableLocator.findAmpCLI(override: finalConfig.ampCLIPath)
        }
        if old.kiroCLIPath != finalConfig.kiroCLIPath {
            kiroCLIPath = ExecutableLocator.findKiroCLI(override: finalConfig.kiroCLIPath)
        }

        if old.refreshMinutes != finalConfig.refreshMinutes {
            scheduleTimer()
        }
        if old.resolvedLanguage != finalConfig.resolvedLanguage && didStart {
            refreshAll()
        }

        let oldEnabled = Set(old.providers.filter { $0.enabled }.map { $0.id })
        let newEnabled = Set(finalConfig.providers.filter { $0.enabled }.map { $0.id })
        let newlyEnabled = newEnabled.subtracting(oldEnabled)
        if didStart && !newlyEnabled.isEmpty {
            let needsFetch = newlyEnabled.contains(where: { readings[$0]?.hasData != true || readings[$0]?.error != nil })
            if needsFetch { refreshAll() }
        }

        rebuildSnapshot()
    }

    func resetConfig() {
        config = AppConfig.default
    }

    func moveProvider(_ id: ProviderID, by offset: Int) {
        guard let index = config.providers.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard target >= 0 && target < config.providers.count else { return }
        var providers = config.providers
        providers.swapAt(index, target)
        config.providers = providers
    }

    /// Reorders by drag and drop: moves `id` to `targetID`'s position.
    func moveProvider(_ id: ProviderID, to targetID: ProviderID) {
        guard id != targetID,
              let from = config.providers.firstIndex(where: { $0.id == id }),
              let to = config.providers.firstIndex(where: { $0.id == targetID }) else { return }
        var providers = config.providers
        let item = providers.remove(at: from)
        providers.insert(item, at: to)
        config.providers = providers
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = nil
        guard !isDemo else { return }
        let interval = TimeInterval(max(1, config.refreshMinutes) * 60)
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshAll() }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    // MARK: Refresh

    func refreshAll() {
        guard !isDemo else { return }
        if isRefreshing {
            pendingRefresh = true
            return
        }
        isRefreshing = true
        Task { [weak self] in
            await self?.performRefresh()
        }
    }

    func refreshIfStale() {
        guard !isRefreshing else { return }
        if let last = lastRefreshFinished, Date().timeIntervalSince(last) < 60 { return }
        refreshAll()
    }

    func refreshNow() async {
        guard !isDemo else { return }
        if isRefreshing {
            while isRefreshing {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            return
        }
        isRefreshing = true
        await performRefresh()
    }

    private func performRefresh() async {
        guard !isDemo else { return }
        let snapshotConfig = config
        let snapshotCredentials = await credentials.resolve()
        let enabledIDs = snapshotConfig.providers.filter { $0.enabled }.map { $0.id }

        guard !enabledIDs.isEmpty else {
            isRefreshing = false
            lastRefreshFinished = Date()
            rebuildSnapshot()
            if pendingRefresh {
                pendingRefresh = false
                refreshAll()
            }
            return
        }

        let results: [(ProviderID, Result<ProviderReading, Error>)] = await withTaskGroup(
            of: (ProviderID, Result<ProviderReading, Error>).self
        ) { group in
            for id in enabledIDs {
                group.addTask {
                    let result = await ProviderFetcher.fetch(id: id, credentials: snapshotCredentials, config: snapshotConfig)
                    return (id, result)
                }
            }
            var collected: [(ProviderID, Result<ProviderReading, Error>)] = []
            for await item in group { collected.append(item) }
            return collected
        }

        let stillEnabled = Set(config.providers.filter { $0.enabled }.map { $0.id })
        var updated = readings
        for (id, result) in results where stillEnabled.contains(id) {
            switch result {
            case .success(let reading):
                var clean = reading
                clean.error = nil
                updated[id] = clean
            case .failure(let error):
                let message = ProviderFetcher.friendlyMessage(error)
                if var existing = updated[id], existing.hasData {
                    existing.error = message
                    updated[id] = existing
                } else {
                    updated[id] = ProviderReading.failed(id, error: message)
                }
            }
        }

        readings = updated
        isRefreshing = false
        lastRefreshFinished = Date()
        AppPaths.saveCache(readings)
        rebuildSnapshot()
        if pendingRefresh {
            pendingRefresh = false
            refreshAll()
        }
    }

    func testProvider(_ id: ProviderID) async {
        guard !testingProviders.contains(id) else { return }
        testingProviders.insert(id)
        defer { testingProviders.remove(id) }
        let creds = await credentials.resolve()
        let result = await ProviderFetcher.fetch(id: id, credentials: creds, config: config)
        switch result {
        case .success(let reading):
            if let error = reading.error {
                testResults[id] = error
            } else {
                testResults[id] = T("Connexion OK", "Connection OK")
            }
        case .failure(let error):
            testResults[id] = ProviderFetcher.friendlyMessage(error)
        }
    }

    func testAllProviders() async {
        let ids = ProviderID.allCases.filter { isProviderReady($0) }
        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { await self.testProvider(id) }
            }
        }
    }

    /// Enables a provider after the user adds a key for it.
    func enableProvider(_ id: ProviderID) {
        guard let index = config.providers.firstIndex(where: { $0.id == id }) else { return }
        if !config.providers[index].enabled {
            config.providers[index].enabled = true
        }
    }

    func redetectCLIs() {
        openCodeCLIPath = ExecutableLocator.findOpenCodeCLI(override: config.openCodeCLIPath)
        grokCLIPath = ExecutableLocator.findGrokCLI(override: config.grokCLIPath)
        antigravityCLIPath = ExecutableLocator.findAntigravityCLI(override: config.antigravityCLIPath)
        codexCLIPath = ExecutableLocator.findCodexCLI(override: config.codexCLIPath)
        copilotCLIPath = ExecutableLocator.findCopilotCLI(override: config.copilotCLIPath)
        cursorCLIPath = ExecutableLocator.findCursorCLI(override: config.cursorCLIPath)
        ampCLIPath = ExecutableLocator.findAmpCLI(override: config.ampCLIPath)
        kiroCLIPath = ExecutableLocator.findKiroCLI(override: config.kiroCLIPath)
        for id in [ProviderID.antigravity, .codex, .copilotCLI, .cursorCLI, .amp, .kiro] where isProviderReady(id) {
            enableProvider(id)
        }
        refreshAll()
    }

    func isProviderReady(_ id: ProviderID) -> Bool {
        switch id {
        case .openCodeGo: return openCodeCLIPath != nil
        case .grokUltra: return grokCLIPath != nil
        case .antigravity: return antigravityCLIPath != nil
        case .codex: return codexCLIPath != nil || (!isDemo && CodexProvider.hasLocalAuth())
        case .copilotCLI: return copilotCLIPath != nil
        case .cursorCLI: return cursorCLIPath != nil
        case .amp: return ampCLIPath != nil
        case .kiro: return kiroCLIPath != nil
        case .claudeCode: return !isDemo && ClaudeCodeProvider.isReady(config: config)
        case .gemini: return !isDemo && GeminiOAuthProvider.hasCredentials()
        default:
            return id.requiredKeys.contains { credentials.isAvailable($0) }
        }
    }

    private func rebuildSnapshot() {
        let segments = BarBuilder.segments(config: config, readings: readings)
        let accessibility = BarBuilder.accessibilityLabel(config: config, readings: readings, segments: segments)
        let tooltip = BarBuilder.tooltip(config: config, readings: readings, segments: segments,
                                         updatedAt: lastRefreshFinished ?? latestDataDate)
        let snapshot = MenuBarSnapshot(
            segments: segments,
            separator: config.separator,
            okColorHex: config.okColorHex,
            warningColorHex: config.warningColorHex,
            criticalColorHex: config.criticalColorHex,
            accessibilityLabel: accessibility,
            tooltip: tooltip
        )
        if snapshot != menuBarSnapshot {
            menuBarSnapshot = snapshot
        }
    }

    // MARK: Launch at login

    func setLaunchAtLogin(_ enabled: Bool) {
        loginItemError = nil
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            loginItemError = T("Ouverture à la connexion : \(error.localizedDescription)", "Open at login: \(error.localizedDescription)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: UI helpers

    /// First launch with no key or CLI detected: the popover shows a setup guide.
    var needsSetup: Bool {
        if ProcessInfo.processInfo.environment["GUEZ_FORCE_ONBOARDING"] == "1" { return true }
        if credentials.isConfigured { return false }
        if openCodeCLIPath != nil || grokCLIPath != nil { return false }
        if antigravityCLIPath != nil || codexCLIPath != nil || copilotCLIPath != nil
            || cursorCLIPath != nil || ampCLIPath != nil || kiroCLIPath != nil { return false }
        if isProviderReady(.claudeCode) || isProviderReady(.gemini) { return false }
        return readings.values.allSatisfy { !$0.hasData }
    }

    var enabledProviders: [ProviderConfig] {
        config.providers.filter { $0.enabled }
    }

    func isHiddenByFilter(_ reading: ProviderReading) -> Bool {
        guard config.filterEnabled, let remaining = reading.remainingPercent else { return false }
        return remaining > Double(config.filterMaxRemaining)
    }

    var latestDataDate: Date? {
        let dates = readings.values.compactMap { $0.updatedAt }
        return dates.max()
    }
}
