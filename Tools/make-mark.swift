import Foundation
import AppKit
import CoreText

// Génère la marque guez pour la barre compacte : « g » Rubik ExtraBold + point, noir sur alpha (image template).
// Usage : make-mark <sortie.png> <chemin_Rubik-ExtraBold.ttf>

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    print("Usage : make-mark <sortie.png> <Rubik-ExtraBold.ttf>")
    exit(2)
}
let outPath = args[0]
let fontURL = URL(fileURLWithPath: args[1])
CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let font = NSFont(name: "Rubik-ExtraBold", size: 100) ?? NSFont.systemFont(ofSize: 100, weight: .heavy)

let size = 64
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else {
    print("Bitmap impossible")
    exit(1)
}
rep.size = NSSize(width: size, height: size)
guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
    print("Contexte impossible")
    exit(1)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
let s = CGFloat(size)
let black = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)

// Lettre « g » centrée optiquement.
let fontSize = 46.0
let letterFont = NSFont(name: font.fontName, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: .heavy)
let letter = NSAttributedString(string: "g", attributes: [
    .font: letterFont,
    .foregroundColor: black
])
let bounds = letter.boundingRect(with: NSSize(width: s, height: s), options: [.usesLineFragmentOrigin, .usesFontLeading])
let origin = NSPoint(x: (s - bounds.width) / 2 - bounds.minX - 1.0,
                     y: (s - bounds.height) / 2 - bounds.minY - 1.0)
letter.draw(at: origin)

// Point signature en haut à droite.
let dotSize: CGFloat = 9.5
let dotRect = NSRect(x: s * 0.70, y: s * 0.70, width: dotSize, height: dotSize)
black.setFill()
NSBezierPath(ovalIn: dotRect).fill()

ctx.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    print("PNG impossible")
    exit(1)
}
do {
    try png.write(to: URL(fileURLWithPath: outPath))
    print("Marque générée : \(outPath)")
} catch {
    print("Écriture impossible : \(error.localizedDescription)")
    exit(1)
}
