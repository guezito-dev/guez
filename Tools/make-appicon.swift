import Foundation
import AppKit
import CoreText

// Génère l'icône de l'app guez (iconset macOS) : carré sombre, « g » Rubik ExtraBold crème, point corail.
// Usage : make-appicon <dossier_iconset> <chemin_Rubik-ExtraBold.ttf>

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    print("Usage : make-appicon <dossier_iconset> <Rubik-ExtraBold.ttf>")
    exit(2)
}
let outDir = args[0]
let fontPath = args[1]
let fontURL = URL(fileURLWithPath: fontPath)
CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let font = NSFont(name: "Rubik-ExtraBold", size: 100) ?? NSFont.systemFont(ofSize: 100, weight: .heavy)

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func drawIcon(size: Int) -> NSBitmapImageRep? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: size, height: size)
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    let s = CGFloat(size)
    let scale = s / 1024.0

    // Fond arrondi, marge de grille macOS.
    let inset: CGFloat = 100 * scale
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius: CGFloat = 186 * scale
    let bg = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor(srgbRed: 0x12 / 255.0, green: 0x13 / 255.0, blue: 0x15 / 255.0, alpha: 1).setFill()
    bg.fill()
    NSColor(srgbRed: 0x2C / 255.0, green: 0x2E / 255.0, blue: 0x33 / 255.0, alpha: 1).setStroke()
    bg.lineWidth = max(1, 7 * scale)
    bg.stroke()

    // Lettre « g » centrée optiquement.
    let fontSize = 610 * scale
    let letterFont = NSFont(name: font.fontName, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: .heavy)
    let letter = NSAttributedString(string: "g", attributes: [
        .font: letterFont,
        .foregroundColor: NSColor(srgbRed: 0xF4 / 255.0, green: 0xF2 / 255.0, blue: 0xEA / 255.0, alpha: 1)
    ])
    let bounds = letter.boundingRect(with: NSSize(width: s, height: s), options: [.usesLineFragmentOrigin, .usesFontLeading])
    let origin = NSPoint(x: (s - bounds.width) / 2 - bounds.minX - 10 * scale,
                         y: (s - bounds.height) / 2 - bounds.minY - 8 * scale)
    letter.draw(at: origin)

    // Point corail, signature de la marque.
    let dotSize = 118 * scale
    let dotRect = NSRect(x: s * 0.665, y: s * 0.665, width: dotSize, height: dotSize)
    NSColor(srgbRed: 0xE2 / 255.0, green: 0x66 / 255.0, blue: 0x4B / 255.0, alpha: 1).setFill()
    NSBezierPath(ovalIn: dotRect).fill()

    ctx.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let variants: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
var ok = true
for (name, size) in variants {
    guard let rep = drawIcon(size: size), let png = rep.representation(using: .png, properties: [:]) else {
        print("Échec \(name)")
        ok = false
        continue
    }
    do {
        try png.write(to: URL(fileURLWithPath: outDir + "/" + name))
    } catch {
        print("Écriture impossible \(name) : \(error.localizedDescription)")
        ok = false
    }
}
print(ok ? "Iconset généré : \(outDir)" : "Iconset incomplet")
exit(ok ? 0 : 1)
