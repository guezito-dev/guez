import AppKit
import SwiftUI
import Combine
import ServiceManagement

// MARK: - Menu bar title

enum BarTitleRenderer {
    static let fontSize: CGFloat = 13.5
    static let iconSize: CGFloat = 16
    static let compactIconSize: CGFloat = 18

    static func baseFont() -> NSFont {
        // Rubik ExtraBold: heaviest weight in the family.
        NSFont.rubik(fontSize, .extraBold)
    }

    static func separatorFont() -> NSFont {
        NSFont.rubik(fontSize, .regular)
    }

    static func attributedTitle(snapshot: MenuBarSnapshot) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let base = baseFont()
        let sep = separatorFont()
        let separatorColor = NSColor.secondaryLabelColor
        let segments = snapshot.segments.isEmpty
            ? [BarSegment(provider: nil, text: "…", level: .unknown)]
            : snapshot.segments
        for (index, segment) in segments.enumerated() {
            if index > 0 {
                result.append(NSAttributedString(
                    string: snapshot.separator.text,
                    attributes: [.font: sep, .foregroundColor: separatorColor]
                ))
            }
            let color = NSColor(hex: snapshot.colorHex(for: segment.level), fallback: GuezPalette.nsCream)
            if let provider = segment.provider,
               let icon = ProviderIconLoader.tintedImage(for: provider, color: color, size: iconSize) {
                let attachment = NSTextAttachment()
                attachment.image = icon
                attachment.bounds = NSRect(x: 0, y: -3.8, width: iconSize, height: iconSize)
                let iconString = NSMutableAttributedString(attachment: attachment)
                iconString.addAttribute(.baselineOffset, value: -0.5, range: NSRange(location: 0, length: iconString.length))
                result.append(iconString)
                result.append(NSAttributedString(string: " ", attributes: [.font: base, .kern: -1.5]))
            }
            result.append(NSAttributedString(
                string: segment.text,
                attributes: [.font: base, .foregroundColor: color]
            ))
        }
        return result
    }

    /// Worst segment level, used to tint the single compact bar icon.
    static func worstLevel(_ segments: [BarSegment]) -> HealthLevel {
        if segments.contains(where: { $0.level == .critical }) { return .critical }
        if segments.contains(where: { $0.level == .warning }) { return .warning }
        if segments.contains(where: { $0.level == .unknown }) { return .unknown }
        return .ok
    }

    /// Compact bar: a single guez mark tinted by the worst level.
    static func compactAttributedTitle(snapshot: MenuBarSnapshot) -> NSAttributedString {
        let level = worstLevel(snapshot.segments)
        let color = NSColor(hex: snapshot.colorHex(for: level), fallback: GuezPalette.nsCream)
        guard let icon = GuezMarkLoader.tintedImage(color: color, size: compactIconSize) else {
            return NSAttributedString(string: "guez", attributes: [.font: baseFont(), .foregroundColor: color])
        }
        let attachment = NSTextAttachment()
        attachment.image = icon
        attachment.bounds = NSRect(x: 0, y: -3.5, width: compactIconSize, height: compactIconSize)
        return NSAttributedString(attachment: attachment)
    }
}

// MARK: - Hover panel

@MainActor
final class HoverPanelController {
    private let panel: NSPanel
    private let hosting: NSHostingView<HoverPanelView>

    init() {
        let placeholder = MenuBarSnapshot(
            segments: [], separator: .dot,
            okColorHex: AppConfig.defaultOKColor,
            warningColorHex: AppConfig.defaultWarningColor,
            criticalColorHex: AppConfig.defaultCriticalColor,
            accessibilityLabel: "guez", tooltip: "guez"
        )
        hosting = NSHostingView(rootView: HoverPanelView(snapshot: placeholder))
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = true
        panel.backgroundColor = GuezPalette.nsSurface
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = hosting
    }

    var isVisible: Bool { panel.isVisible }

    func show(snapshot: MenuBarSnapshot, below button: NSStatusBarButton) {
        hosting.rootView = HoverPanelView(snapshot: snapshot)
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let width = max(80, ceil(fitting.width))
        let height = max(30, ceil(fitting.height))
        guard let window = button.window, let screen = window.screen else { return }
        let buttonRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        var x = buttonRect.midX - width / 2
        x = min(max(visible.minX + 6, x), visible.maxX - width - 6)
        let y = buttonRect.minY - height - 6
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        if !panel.isVisible {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        } else {
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        panel.contentView?.layer?.removeAllAnimations()
        panel.alphaValue = 1
        panel.orderOut(nil)
    }
}

// MARK: - Popover panel (square corners)

@MainActor
final class PopoverPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

enum PopoverPlacement {
    static let width: CGFloat = 392
    static let gap: CGFloat = 4
    static let margin: CGFloat = 6

    /// Rectangle below the menu bar item, right-aligned, clamped to the visible screen.
    static func frame(contentSize: CGSize, buttonRect: NSRect, visibleFrame: NSRect) -> NSRect {
        let width = contentSize.width
        let height = contentSize.height
        var x = buttonRect.maxX - width
        x = min(max(visibleFrame.minX + margin, x), visibleFrame.maxX - width - margin)
        var y = buttonRect.minY - gap - height
        if y < visibleFrame.minY + margin {
            y = visibleFrame.minY + margin
        }
        return NSRect(x: round(x), y: round(y), width: width, height: height)
    }
}

@MainActor
final class PopoverPanelController: NSObject, NSWindowDelegate {
    private let panel: PopoverPanel
    private let hosting: NSHostingView<PopoverView>
    private var localMonitor: Any?
    private var anchorRect: NSRect = .zero
    private var anchorScreen: NSScreen?
    private var cancellables = Set<AnyCancellable>()

    init(store: UsageStore, actions: PopoverActions) {
        hosting = NSHostingView(rootView: PopoverView(store: store, actions: actions))
        panel = PopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: PopoverPlacement.width, height: 600),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.isOpaque = true
        panel.backgroundColor = GuezPalette.nsBackground
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.contentView = hosting
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.hide() }

        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.resizeIfNeeded() }
            }
            .store(in: &cancellables)
    }

    var isVisible: Bool { panel.isVisible }

    private func fittingSize() -> CGSize {
        hosting.frame = NSRect(x: 0, y: 0, width: PopoverPlacement.width, height: 100)
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let size = CGSize(width: PopoverPlacement.width, height: max(120, ceil(fitting.height)))
        // Restore the hosting frame right away: resizeIfNeeded keeps the panel
        // untouched when the height is unchanged, and leaving the view at the
        // temporary 100 pt height produced the black band above the popover.
        hosting.frame = NSRect(origin: .zero, size: size)
        return size
    }

    func debugFittingFrameInvariant() -> Bool {
        let size = fittingSize()
        return abs(hosting.frame.width - size.width) < 0.5 && abs(hosting.frame.height - size.height) < 0.5
    }

    private func position() {
        guard let screen = anchorScreen else { return }
        let size = fittingSize()
        let frame = PopoverPlacement.frame(contentSize: size, buttonRect: anchorRect, visibleFrame: screen.visibleFrame)
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.setFrame(frame, display: true)
    }

    private func resizeIfNeeded() {
        guard panel.isVisible, let screen = anchorScreen else { return }
        let size = fittingSize()
        if abs(panel.frame.height - size.height) > 0.5 || abs(panel.frame.width - size.width) > 0.5 {
            let frame = PopoverPlacement.frame(contentSize: size, buttonRect: anchorRect, visibleFrame: screen.visibleFrame)
            hosting.frame = NSRect(origin: .zero, size: size)
            panel.setFrame(frame, display: true)
            hosting.frame = NSRect(origin: .zero, size: size)
        }
    }

    func show(below button: NSStatusBarButton) {
        guard let window = button.window, let screen = window.screen else { return }
        anchorRect = window.convertToScreen(button.convert(button.bounds, to: nil))
        anchorScreen = screen
        position()
        if !panel.isVisible {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            panel.makeKey()
        } else {
            panel.orderFrontRegardless()
            panel.makeKey()
        }
        installMonitors()
    }

    func hide() {
        removeMonitors()
        panel.contentView?.layer?.removeAllAnimations()
        panel.alphaValue = 1
        panel.orderOut(nil)
    }

    private func installMonitors() {
        removeMonitors()
        // Local monitor only (Escape): no global monitor, so no
        // "input monitoring" permission prompt (kTCCServiceListenEvent).
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                self.hide()
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Clicking the menu bar item makes the panel lose key just before
        // the toggle action: let the action close the panel without reopening it.
        if anchorRect.contains(NSEvent.mouseLocation) { return }
        hide()
    }

    deinit {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }
}

// MARK: - Menu bar

@MainActor
final class StatusBarController: NSResponder {
    private let store: UsageStore
    private let statusItem: NSStatusItem
    private var popoverPanel: PopoverPanelController!
    private let hoverPanel = HoverPanelController()
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var trackingArea: NSTrackingArea?
    private var hoverShowWorkItem: DispatchWorkItem?
    private var hoverHideWorkItem: DispatchWorkItem?
    private var isCompact = false
    private let openSettingsHandler: (SettingsTab) -> Void

    init(store: UsageStore, openSettings: @escaping (SettingsTab) -> Void, autosave: Bool = true) {
        self.store = store
        self.openSettingsHandler = openSettings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        let actions = PopoverActions(
            openSettings: { [weak self] in
                self?.closePopover()
                openSettings(.providers)
            },
            openAccounts: { [weak self] in
                self?.closePopover()
                openSettings(.accounts)
            },
            refresh: { [weak self] in
                self?.store.refreshAll()
            },
            quit: {
                NSApp.terminate(nil)
            }
        )

        popoverPanel = PopoverPanelController(store: store, actions: actions)

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.imagePosition = .noImage
            button.appearance = nil
            button.setAccessibilityRole(.button)
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            button.addTrackingArea(area)
            trackingArea = area
        }
        if autosave {
            statusItem.autosaveName = AppIdentity.statusItemAutosaveName
        }

        update(snapshot: store.menuBarSnapshot)

        store.$menuBarSnapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                self?.update(snapshot: snapshot)
            }
            .store(in: &cancellables)

        store.$config
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshBar()
            }
            .store(in: &cancellables)

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshBar() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.hideHoverPanel() }
        })
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    deinit {
        hoverShowWorkItem?.cancel()
        hoverHideWorkItem?.cancel()
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var button: NSStatusBarButton? { statusItem.button }

    private func refreshBar() {
        update(snapshot: store.menuBarSnapshot)
    }

    func update(snapshot: MenuBarSnapshot, forceCompact: Bool? = nil) {
        guard let button = statusItem.button else { return }
        let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let compact = forceCompact ?? store.config.resolvedCompactBar.resolved(for: screen)
        isCompact = compact
        if compact {
            button.attributedTitle = BarTitleRenderer.compactAttributedTitle(snapshot: snapshot)
        } else {
            button.attributedTitle = BarTitleRenderer.attributedTitle(snapshot: snapshot)
        }
        // No raw native tooltip: hover always shows the styled panel.
        button.toolTip = nil
        button.setAccessibilityLabel(snapshot.accessibilityLabel)
        if hoverPanel.isVisible {
            hoverPanel.show(snapshot: snapshot, below: button)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        guard statusItem.button != nil, !popoverPanel.isVisible else { return }
        hoverHideWorkItem?.cancel()
        hoverHideWorkItem = nil
        hoverShowWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, let button = self.statusItem.button, !self.popoverPanel.isVisible else { return }
                self.hoverPanel.show(snapshot: self.store.menuBarSnapshot, below: button)
            }
        }
        hoverShowWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    override func mouseExited(with event: NSEvent) {
        hoverShowWorkItem?.cancel()
        hoverShowWorkItem = nil
        hoverHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.hoverPanel.hide() }
        }
        hoverHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func hideHoverPanel() {
        hoverShowWorkItem?.cancel()
        hoverShowWorkItem = nil
        hoverHideWorkItem?.cancel()
        hoverHideWorkItem = nil
        hoverPanel.hide()
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popoverPanel.isVisible {
            closePopover()
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let button = statusItem.button, !popoverPanel.isVisible else { return }
        hideHoverPanel()
        store.refreshIfStale()
        popoverPanel.show(below: button)
    }

    func closePopover() {
        if popoverPanel.isVisible {
            popoverPanel.hide()
        }
    }
}

// MARK: - Window placement

enum WindowPlacement {
    /// Centers a window in the visible screen area (excluding menu bar and Dock).
    static func centered(size: CGSize, in visibleFrame: NSRect) -> NSRect {
        let x = visibleFrame.midX - size.width / 2
        let y = visibleFrame.midY - size.height / 2
        return NSRect(x: round(x), y: round(y), width: size.width, height: size.height)
    }
}

// MARK: - App delegate

enum RunMode: Equatable {
    case normal
    case diagnose
    case snapshot(directory: URL, target: String, tab: Int, demo: Bool, secretMode: SecretStorageMode?, empty: Bool)
    case loginItem(command: String)

    var isDemo: Bool {
        if case .snapshot(_, _, _, let demo, _, _) = self { return demo }
        return false
    }

    var isEmptyDemo: Bool {
        if case .snapshot(_, _, _, _, _, let empty) = self { return empty }
        return false
    }

    var demoSecretMode: SecretStorageMode? {
        if case .snapshot(_, _, _, _, let mode, _) = self { return mode }
        return nil
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store: UsageStore
    var mode: RunMode
    private var statusBar: StatusBarController?
    private var settingsWindow: NSWindow?

    init(mode: RunMode) {
        self.mode = mode
        self.store = UsageStore(demo: mode.isDemo, emptyDemo: mode.isEmptyDemo)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        switch mode {
        case .normal:
            let isFirstLaunch = !FileManager.default.fileExists(atPath: AppPaths.configURL.path)
                && !FileManager.default.fileExists(atPath: AppPaths.secretSettingsURL.path)
                && !FileManager.default.fileExists(atPath: AppPaths.credentialsURL.path)
            statusBar = StatusBarController(store: store, openSettings: { [weak self] tab in
                self?.openSettings(tab: tab)
            })
            store.start()
            if isFirstLaunch && store.needsSetup {
                openSettings(tab: .accounts)
            }
        case .diagnose, .snapshot:
            break
        case .loginItem(let command):
            switch command {
            case "on": store.setLaunchAtLogin(true)
            case "off": store.setLaunchAtLogin(false)
            default: break
            }
            let status = SMAppService.mainApp.status
            print("LOGIN-ITEM commande=\(command) statut=\(status.rawValue) actif=\(store.launchAtLogin) erreur=\(store.loginItemError ?? "aucune")")
            exit(0)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag && mode == .normal {
            statusBar?.showPopover()
        }
        return true
    }

    // MARK: Settings

    /// Menu bar screen (or cursor screen) used to center the settings window.
    private func settingsScreen() -> NSScreen? {
        if let screen = statusBar?.button?.window?.screen { return screen }
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) { return screen }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func centerSettingsWindow(_ window: NSWindow) {
        guard let screen = settingsScreen() else {
            window.center()
            return
        }
        window.setFrame(
            WindowPlacement.centered(size: window.frame.size, in: screen.visibleFrame),
            display: true
        )
    }

    func openSettings(tab: SettingsTab = .providers) {
        if let existing = settingsWindow {
            existing.contentViewController = NSHostingController(
                rootView: SettingsView(store: store, credentials: store.credentials, initialTab: tab)
            )
            existing.title = T("Réglages \(AppIdentity.appName)", "\(AppIdentity.appName) Settings")
            existing.appearance = NSAppearance(named: .darkAqua)
            existing.backgroundColor = GuezPalette.nsBackground
            centerSettingsWindow(existing)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(
            rootView: SettingsView(store: store, credentials: store.credentials, initialTab: tab)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = T("Réglages \(AppIdentity.appName)", "\(AppIdentity.appName) Settings")
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = GuezPalette.nsBackground
        window.contentViewController = hosting
        window.isReleasedWhenClosed = false
        centerSettingsWindow(window)
        window.makeKeyAndOrderFront(nil)
        settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Diagnostics

    private func prepareData() async {
        await store.refreshNow()
    }

    func runDiagnose() async {
        await prepareData()
        print(DiagnosticReport.text(store: store))
    }

    // MARK: Snapshots

    func runSnapshot(directory: URL, target: String, tab: Int) async -> Int32 {
        if !store.isDemo {
            await prepareData()
        } else if let mode = mode.demoSecretMode {
            store.credentials.storageMode = mode
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let ok: Bool
        switch target {
        case "bar":
            ok = await captureBar(to: directory, compact: false)
        case "compact":
            ok = await captureBar(to: directory, compact: true)
        case "hover":
            ok = captureHover(to: directory)
        case "popover":
            ok = capturePopover(to: directory)
        case "settings":
            let settingsTab = SettingsTab(rawValue: tab) ?? .providers
            ok = captureSettings(tab: settingsTab, to: directory)
        default:
            print("Cible inconnue : \(target) (attendu : bar, compact, hover, popover ou settings)")
            ok = false
        }
        return ok ? 0 : 1
    }

    private func captureBar(to directory: URL, compact: Bool) async -> Bool {
        if statusBar == nil {
            statusBar = StatusBarController(store: store, openSettings: { _ in }, autosave: false)
        }
        // Let the menu bar lay out and draw the item, then force the requested mode
        // (StatusBarController subscriptions may have reapplied the screen mode meanwhile).
        try? await Task.sleep(nanoseconds: 500_000_000)
        statusBar?.update(snapshot: store.menuBarSnapshot, forceCompact: compact)
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard let button = statusBar?.button else {
            print("Bouton de barre introuvable.")
            return false
        }
        button.layoutSubtreeIfNeeded()
        let size = button.bounds.size
        guard size.width > 10, size.height > 4 else {
            print("Bouton de barre non dimensionné (\(size.width) x \(size.height)).")
            return false
        }
        // Draw the attributed title directly at 3x so text and icons stay sharp.
        let scale: CGFloat = 3
        let pixelWidth = Int(ceil(size.width * scale))
        let pixelHeight = Int(ceil(size.height * scale))
        guard let composed = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return false }
        composed.size = size
        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: composed) {
            NSGraphicsContext.current = context
            GuezPalette.nsBackground.setFill()
            NSRect(origin: .zero, size: size).fill()
            let title = button.attributedTitle
            let titleSize = title.size()
            let drawRect = NSRect(x: (size.width - titleSize.width) / 2,
                                  y: (size.height - titleSize.height) / 2,
                                  width: titleSize.width,
                                  height: titleSize.height)
            title.draw(in: drawRect)
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        let url = directory.appendingPathComponent(compact ? "bar-compact.png" : "bar.png")
        guard let png = composed.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: url)
        } catch {
            print("Écriture impossible : \(error.localizedDescription)")
            return false
        }
        if compact {
            print("BARRE COMPACTE: marque guez, niveau \(BarTitleRenderer.worstLevel(store.menuBarSnapshot.segments).rawValue)")
        } else {
            print("BARRE: \(BarBuilder.plainText(store.menuBarSnapshot.segments, separator: store.menuBarSnapshot.separator))")
        }
        print("Capture barre : \(url.path) (\(pixelWidth)x\(pixelHeight) px)")
        return true
    }

    private func captureHover(to directory: URL) -> Bool {
        let view = HoverPanelView(snapshot: store.menuBarSnapshot)
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let width = max(80, ceil(fitting.width))
        let height = max(30, ceil(fitting.height))
        return renderHosting(view, width: width, to: directory.appendingPathComponent("hover.png"),
                             background: GuezPalette.nsBackground, fixedHeight: height)
    }

    private func renderHosting<V: View>(_ view: V, width: CGFloat, to url: URL, background: NSColor, fixedHeight: CGFloat? = nil) -> Bool {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: 100)
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let height = fixedHeight ?? max(60, ceil(fitting.height))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.backgroundColor = background
        window.contentView = hosting
        window.appearance = NSAppearance(named: .darkAqua)
        window.setFrameOrigin(NSPoint(x: -12000, y: -12000))
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.45))

        // 3x render for sharp snapshots even off-screen (where scale is 1).
        let scale: CGFloat = 3
        let pixelWidth = Int(width * scale)
        let pixelHeight = Int(height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            print("Bitmap impossible pour \(url.lastPathComponent)")
            window.close()
            return false
        }
        rep.size = NSSize(width: width, height: height)
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.close()

        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: url)
        } catch {
            print("Écriture impossible : \(error.localizedDescription)")
            return false
        }
        print("Capture : \(url.path) (\(rep.pixelsWide)x\(rep.pixelsHigh) px, hauteur logique \(Int(height)))")
        return true
    }

    private func capturePopover(to directory: URL) -> Bool {
        let actions = PopoverActions(openSettings: {}, openAccounts: {}, refresh: {}, quit: {})
        let view = PopoverView(store: store, actions: actions)
        return renderHosting(view, width: 392, to: directory.appendingPathComponent("popover.png"),
                             background: GuezPalette.nsBackground)
    }

    private func captureSettings(tab: SettingsTab, to directory: URL) -> Bool {
        let view = SettingsView(store: store, credentials: store.credentials, initialTab: tab)
        let name = "settings-\(tab.rawValue).png"
        return renderHosting(view, width: 800, to: directory.appendingPathComponent(name),
                             background: GuezPalette.nsBackground)
    }
}

// MARK: - Diagnostic report

enum DiagnosticReport {
    @MainActor
    static func text(store: UsageStore) -> String {
        var lines: [String] = []
        lines.append("guez · diagnostic")
        lines.append("Date : \(Formatting.resetAbsolute(Date()))")
        lines.append("Config : mode=\(store.config.displayMode.rawValue) filtre=\(store.config.filterEnabled ? "oui (\(store.config.filterMaxRemaining) %)" : "non") alerte=\(store.config.warningThreshold) % critique=\(store.config.criticalThreshold) % fenêtre Go=\(store.config.goWindow.rawValue)")
        lines.append("")

        for provider in store.config.providers {
            let reading = store.readings[provider.id]
            let badge = BarBuilder.sanitizedBadge(provider.badge, fallback: provider.id.defaultBadge)
            lines.append("[\(badge)] \(provider.id.displayName) · activé: \(provider.enabled ? "oui" : "non")")
            guard let reading else {
                lines.append("  aucune donnée")
                lines.append("")
                continue
            }
            if let plan = reading.plan, !plan.isEmpty {
                lines.append("  formule : \(plan)")
            }
            if reading.hasData {
                let used = reading.usedPercent.map { Formatting.decimalPercent($0) } ?? "n/a"
                let remaining = reading.remainingPercent.map { Formatting.decimalPercent($0) } ?? "n/a"
                lines.append("  utilisé : \(used) · reste : \(remaining) · limité : \(reading.limited ? "oui" : "non")")
                lines.append("  principal : \(reading.primaryLabel)")
                if let headline = reading.headline { lines.append("  résumé : \(headline)") }
            } else {
                lines.append("  aucune donnée en cache")
            }
            if let error = reading.error { lines.append("  erreur : \(error)") }
            for meter in reading.meters {
                var parts = [
                    "reste \(Formatting.decimalPercent(meter.remainingPercent))",
                    "utilisé \(Formatting.decimalPercent(meter.usedPercent))",
                    meter.limited ? "limité" : "ok"
                ]
                if let detail = meter.detail { parts.append(detail) }
                if let resets = meter.resetsAt {
                    parts.append("reset \(Formatting.resetAbsolute(resets)) (\(Formatting.resetRelative(resets)))")
                }
                lines.append("  · \(meter.label) : \(parts.joined(separator: " · "))")
            }
            for note in reading.notes {
                lines.append("  note : \(note)")
            }
            lines.append("")
        }

        let segments = store.menuBarSnapshot.segments
        lines.append("SEGMENTS:")
        for segment in segments {
            lines.append("  \(segment.text) (\(segment.level.rawValue))")
        }
        lines.append("BAR: \(BarBuilder.plainText(segments, separator: store.menuBarSnapshot.separator))")
        lines.append("LIBELLÉ ACCESSIBILITÉ: \(store.menuBarSnapshot.accessibilityLabel)")
        lines.append("INFOBULLE:")
        for line in store.menuBarSnapshot.tooltip.components(separatedBy: "\n") {
            lines.append("  \(line)")
        }
        return lines.joined(separator: "\n")
    }
}
