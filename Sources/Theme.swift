import SwiftUI
import AppKit
import CoreText

// MARK: - Palette guez.dev

enum GuezPalette {
    static let background = Color(hex: "#0B0B0B")
    static let surface = Color(hex: "#141414")
    static let surface2 = Color(hex: "#1A1A1A")
    static let border = Color(hex: "#262626")
    static let borderSoft = Color(hex: "#1E1E1E")
    static let cream = Color(hex: "#F4F2EA")
    static let muted = Color(hex: "#9A9A94")
    static let faint = Color(hex: "#77776F")
    static let coral = Color(hex: "#E2664B")
    static let ok = Color(hex: "#00E5C3")
    static let warning = Color(hex: "#FFD60A")
    static let critical = Color(hex: "#FF2E88")
    static let unknown = Color(hex: "#8E8E88")

    static let nsBackground = NSColor(hex: "#0B0B0B")
    static let nsCream = NSColor(hex: "#F4F2EA")
    static let nsMuted = NSColor(hex: "#9A9A94")
    static let nsCoral = NSColor(hex: "#E2664B")
}

// MARK: - Polices

enum RubikWeight: String {
    case regular = "Rubik-Regular"
    case medium = "Rubik-Medium"
    case semibold = "Rubik-SemiBold"
    case bold = "Rubik-Bold"
    case extraBold = "Rubik-ExtraBold"
}

enum FontRegistrar {
    private static var didRegister = false

    static func registerBundledFonts() {
        guard !didRegister else { return }
        didRegister = true
        let fm = FileManager.default
        var directories: [URL] = []
        if let resource = Bundle.main.resourceURL {
            directories.append(resource.appendingPathComponent("Fonts", isDirectory: true))
        }
        directories.append(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Fonts", isDirectory: true))
        directories.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Fonts", isDirectory: true))
        for directory in directories {
            guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { continue }
            let fonts = files.filter { $0.pathExtension.lowercased() == "ttf" || $0.pathExtension.lowercased() == "otf" }
            if fonts.isEmpty { continue }
            for url in fonts {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
            break
        }
    }
}

extension Font {
    static func rubik(_ size: CGFloat, _ weight: RubikWeight = .regular) -> Font {
        .custom(weight.rawValue, size: size)
    }

    static func unbounded(_ size: CGFloat) -> Font {
        .custom("Unbounded-SemiBold", size: size)
    }
}

extension NSFont {
    static func rubik(_ size: CGFloat, _ weight: RubikWeight = .regular) -> NSFont {
        if let font = NSFont(name: weight.rawValue, size: size) { return font }
        return NSFont.systemFont(ofSize: size, weight: weight == .extraBold ? .heavy : .semibold)
    }
}

// MARK: - Icônes fournisseurs

enum ProviderIconLoader {
    private static var cache: [ProviderID: NSImage] = [:]

    static func templateImage(for provider: ProviderID) -> NSImage? {
        if let cached = cache[provider] { return cached }
        let name = provider.rawValue
        var candidates: [URL] = []
        if let resource = Bundle.main.resourceURL {
            candidates.append(resource.appendingPathComponent("Icons/\(name).png"))
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Icons/\(name).png"))
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Icons/\(name).png"))
        for url in candidates {
            if let image = NSImage(contentsOf: url) {
                image.isTemplate = true
                cache[provider] = image
                return image
            }
        }
        return nil
    }

    static func tintedImage(for provider: ProviderID, color: NSColor, size: CGFloat) -> NSImage? {
        guard let base = templateImage(for: provider) else { return nil }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            base.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            color.set()
            rect.fill(using: .sourceIn)
            return true
        }
        image.isTemplate = false
        return image
    }
}

struct ProviderIcon: View {
    let provider: ProviderID
    var size: CGFloat = 16
    var color: Color = GuezPalette.cream

    var body: some View {
        if let image = ProviderIconLoader.templateImage(for: provider) {
            Image(nsImage: image)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(color)
        } else {
            Rectangle()
                .fill(color.opacity(0.35))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Marque guez (barre compacte)

enum GuezMarkLoader {
    private static var cached: NSImage?

    static func templateImage() -> NSImage? {
        if let cached { return cached }
        var candidates: [URL] = []
        if let resource = Bundle.main.resourceURL {
            candidates.append(resource.appendingPathComponent("Icons/guez-mark.png"))
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Icons/guez-mark.png"))
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Icons/guez-mark.png"))
        for url in candidates {
            if let image = NSImage(contentsOf: url) {
                image.isTemplate = true
                cached = image
                return image
            }
        }
        return nil
    }

    static func tintedImage(color: NSColor, size: CGFloat) -> NSImage? {
        guard let base = templateImage() else { return nil }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            base.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            color.set()
            rect.fill(using: .sourceIn)
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// Infobulle flottante de la barre (compacte ou complète) : les forfaits en couleur,
/// Rubik ExtraBold, nom court et jauge fine.
struct HoverPanelView: View {
    let snapshot: MenuBarSnapshot

    private var updatedTime: String? {
        let first = snapshot.tooltip.components(separatedBy: "\n").first ?? ""
        guard let range = first.range(of: " · ") else { return nil }
        let value = String(first[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private var providerSegments: [BarSegment] {
        snapshot.segments.filter { $0.provider != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Text("guez")
                    .font(.unbounded(11))
                    .foregroundStyle(GuezPalette.cream)
                Rectangle()
                    .fill(GuezPalette.coral)
                    .frame(width: 4, height: 4)
                if let updatedTime {
                    Text(updatedTime)
                        .font(.rubik(10.5, .regular))
                        .foregroundStyle(GuezPalette.muted)
                        .padding(.leading, 2)
                }
                Spacer(minLength: 0)
            }
            if providerSegments.isEmpty {
                let segment = snapshot.segments.first
                Text(segment?.text ?? "…")
                    .font(.rubik(13.5, .extraBold))
                    .foregroundStyle(Color(hex: snapshot.colorHex(for: segment?.level ?? .unknown)))
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(providerSegments.enumerated()), id: \.offset) { _, segment in
                        HoverProviderCell(segment: segment, colorHex: snapshot.colorHex(for: segment.level))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(width: providerSegments.isEmpty ? nil : 368, alignment: .leading)
        .background(GuezPalette.surface)
        .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        .fixedSize(horizontal: providerSegments.isEmpty, vertical: true)
    }
}

private struct HoverProviderCell: View {
    let segment: BarSegment
    let colorHex: String

    private var color: Color { Color(hex: colorHex) }

    private var fraction: Double {
        let cleaned = segment.text
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(cleaned) else { return 0 }
        return min(1, max(0, value / 100))
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                if let provider = segment.provider {
                    ProviderIcon(provider: provider, size: 15, color: color)
                }
                Text(segment.text)
                    .font(.rubik(14, .extraBold))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            Text(segment.provider?.shortName ?? "")
                .font(.rubik(10, .regular))
                .foregroundStyle(GuezPalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            DottedBar(fraction: fraction, color: color, rows: 3, dotSize: 2, spacing: 1.5)
        }
        .frame(width: 76)
    }
}

// MARK: - Barre à points moderne

/// Calculs purs de la barre à points, testables sans rendu.
enum DottedBarMetrics {
    static func dotCount(width: CGFloat, dotSize: CGFloat, spacing: CGFloat) -> Int {
        guard width > 0, dotSize > 0 else { return 0 }
        let gap = max(0, spacing)
        return max(1, Int((width + gap) / (dotSize + gap)))
    }

    static func filledCount(fraction: Double, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let clamped = fraction.isFinite ? min(1, max(0, fraction)) : 0
        return Int((clamped * Double(count)).rounded())
    }

    /// Opacité de départ du dégradé : plus l'usage monte, plus le dégradé est marqué.
    static func gradientStartOpacity(fraction: Double) -> Double {
        let clamped = fraction.isFinite ? min(1, max(0, fraction)) : 0
        return 0.30 + 0.30 * clamped
    }

    /// Hauteur totale de la grille de points pour un nombre d'étages donné.
    static func height(rows: Int, dotSize: CGFloat, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(max(1, rows))
        return count * dotSize + (count - 1) * max(0, spacing)
    }
}

/// Barre de progression en grille de petits carrés sur plusieurs étages,
/// portion remplie en dégradé selon le niveau et l'usage.
struct DottedBar: View {
    let fraction: Double
    let color: Color
    var rows: Int = 3
    var dotSize: CGFloat = 3
    var spacing: CGFloat = 2

    var body: some View {
        Canvas { context, size in
            let rowCount = max(1, rows)
            let count = DottedBarMetrics.dotCount(width: size.width, dotSize: dotSize, spacing: spacing)
            guard count > 0 else { return }
            let step = dotSize + spacing
            let totalWidth = CGFloat(count) * dotSize + CGFloat(count - 1) * spacing
            let startX = (size.width - totalWidth) / 2
            let totalHeight = DottedBarMetrics.height(rows: rowCount, dotSize: dotSize, spacing: spacing)
            let startY = (size.height - totalHeight) / 2
            var filled = Path()
            var empty = Path()
            let filledCount = DottedBarMetrics.filledCount(fraction: fraction, count: count)
            for row in 0..<rowCount {
                let y = startY + CGFloat(row) * step
                for index in 0..<count {
                    let rect = CGRect(x: startX + CGFloat(index) * step, y: y, width: dotSize, height: dotSize)
                    if index < filledCount {
                        filled.addRect(rect)
                    } else {
                        empty.addRect(rect)
                    }
                }
            }
            context.fill(empty, with: .color(GuezPalette.surface2))
            if filledCount > 0 {
                let endX = startX + CGFloat(filledCount - 1) * step + dotSize
                let startOpacity = DottedBarMetrics.gradientStartOpacity(fraction: fraction)
                let gradient = Gradient(colors: [color.opacity(startOpacity), color])
                context.fill(
                    filled,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: startX, y: 0),
                        endPoint: CGPoint(x: endX, y: 0)
                    )
                )
            }
        }
        .frame(height: DottedBarMetrics.height(rows: rows, dotSize: dotSize, spacing: spacing))
        .accessibilityHidden(true)
    }
}

// MARK: - Palettes prédéfinies

enum PalettePreset: String, CaseIterable, Identifiable {
    case guez
    case daltonien
    case personnalisee

    var id: String { rawValue }

    var label: String {
        switch self {
        case .guez: return "guez"
        case .daltonien: return T("Daltonien", "Colorblind")
        case .personnalisee: return T("Personnalisée", "Custom")
        }
    }

    static let guezColors = (ok: AppConfig.defaultOKColor, warning: AppConfig.defaultWarningColor, critical: AppConfig.defaultCriticalColor)
    static let daltonienColors = (ok: "#6FA8DC", warning: "#E0B15C", critical: "#D96C8A")

    static func current(ok: String, warning: String, critical: String) -> PalettePreset {
        let normalize: (String) -> String = { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        let o = normalize(ok), w = normalize(warning), c = normalize(critical)
        if o == guezColors.ok && w == guezColors.warning && c == guezColors.critical { return .guez }
        if o == daltonienColors.ok && w == daltonienColors.warning && c == daltonienColors.critical { return .daltonien }
        return .personnalisee
    }
}

// MARK: - Contrôles guez

final class HoverState: ObservableObject {
    @Published var hovering = false
}

struct GuezSection<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.rubik(12, .semibold))
                    .foregroundStyle(GuezPalette.cream)
                    .padding(.leading, 2)
            }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GuezPalette.surface)
            .overlay(Rectangle().strokeBorder(GuezPalette.border, lineWidth: 1))
        }
    }
}

/// Choix en texte simple, sans boîte ni bouton encadré : option active en crème avec filet corail.
struct TextChoicePicker<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 14) {
            ForEach(options, id: \.self) { option in
                TextChoiceButton(
                    title: label(option),
                    selected: option == selection
                ) {
                    selection = option
                }
            }
        }
    }
}

private struct TextChoiceButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.rubik(12, selected ? .semibold : .regular))
                    .foregroundStyle(selected ? GuezPalette.cream : (hover.hovering ? GuezPalette.cream : GuezPalette.muted))
                Rectangle()
                    .fill(selected ? GuezPalette.coral : Color.clear)
                    .frame(height: 2)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct GuezHairline: View {
    var body: some View {
        Rectangle()
            .fill(GuezPalette.borderSoft)
            .frame(height: 1)
    }
}

// MARK: - Couleurs

extension NSColor {
    convenience init(hex: String, fallback: NSColor = NSColor(srgbRed: 0.56, green: 0.56, blue: 0.56, alpha: 1)) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        if cleaned.count == 6, let value = UInt64(cleaned, radix: 16) {
            let r = CGFloat((value >> 16) & 0xFF) / 255.0
            let g = CGFloat((value >> 8) & 0xFF) / 255.0
            let b = CGFloat(value & 0xFF) / 255.0
            self.init(srgbRed: r, green: g, blue: b, alpha: 1)
            return
        }
        let base = fallback.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.56, green: 0.56, blue: 0.56, alpha: 1)
        self.init(srgbRed: base.redComponent, green: base.greenComponent, blue: base.blueComponent, alpha: 1)
    }
}

extension Color {
    init(hex: String, fallback: Color = Color(white: 0.56)) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            self = fallback
            return
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    var hexString: String {
        let ns = NSColor(self)
        guard let rgb = ns.usingColorSpace(.sRGB) else { return "#808080" }
        let r = Int(round(min(1, max(0, rgb.redComponent)) * 255))
        let g = Int(round(min(1, max(0, rgb.greenComponent)) * 255))
        let b = Int(round(min(1, max(0, rgb.blueComponent)) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

extension AppConfig {
    func color(for level: HealthLevel) -> Color {
        switch level {
        case .ok: return Color(hex: okColorHex)
        case .warning: return Color(hex: warningColorHex)
        case .critical: return Color(hex: criticalColorHex)
        case .unknown: return GuezPalette.unknown
        }
    }

    func nsColor(for level: HealthLevel) -> NSColor {
        switch level {
        case .ok: return NSColor(hex: okColorHex, fallback: .systemGreen)
        case .warning: return NSColor(hex: warningColorHex, fallback: .systemOrange)
        case .critical: return NSColor(hex: criticalColorHex, fallback: .systemRed)
        case .unknown: return NSColor(hex: "#8E8E88", fallback: .secondaryLabelColor)
        }
    }

    func color(forMeter meter: Meter) -> Color {
        let level = HealthRules.level(remainingPercent: meter.remainingPercent, limited: meter.limited, config: self)
        return color(for: level)
    }
}
