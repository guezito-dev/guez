import Foundation
import AppKit
import CoreGraphics
import CoreText
import ImageIO
import AVFoundation
import UniformTypeIdentifiers

// Génère le visuel d'accueil (hero.png), l'affiche et la vidéo de présentation à partir
// des captures réelles rendues par l'app en mode démo.
// Usage : make-media <dossier_captures> <dossier_media>

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    print("Usage : make-media <dossier_captures> <dossier_media>")
    exit(2)
}
let shotsDir = URL(fileURLWithPath: arguments[1])
let mediaDir = URL(fileURLWithPath: arguments[2])
try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)

// MARK: - Polices et couleurs

let fontsDir = URL(fileURLWithPath: "Resources/Fonts")
for name in ["Rubik-Regular.ttf", "Rubik-Medium.ttf", "Rubik-SemiBold.ttf", "Rubik-Bold.ttf",
             "Rubik-ExtraBold.ttf", "Unbounded-SemiBold.ttf"] {
    CTFontManagerRegisterFontsForURL(fontsDir.appendingPathComponent(name) as CFURL, .process, nil)
}

func font(_ name: String, _ size: CGFloat) -> CTFont {
    CTFontCreateWithName(name as CFString, size, nil)
}

func color(_ hex: String, alpha: CGFloat = 1) -> CGColor {
    let trimmed = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
    let value = UInt64(trimmed, radix: 16) ?? 0
    let r = CGFloat((value >> 16) & 0xFF) / 255
    let g = CGFloat((value >> 8) & 0xFF) / 255
    let b = CGFloat(value & 0xFF) / 255
    return CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
}

let bg = color("#0B0B0B")
let surface = color("#141414")
let border = color("#262626")
let cream = color("#F4F2EA")
let muted = color("#9A9A94")
let faint = color("#77776F")
let coral = color("#E2664B")
let ok = color("#00E5C3")
let warning = color("#FFD60A")
let critical = color("#FF2E88")

// MARK: - Images

func loadImage(_ name: String) -> CGImage {
    let url = shotsDir.appendingPathComponent(name)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        print("Image introuvable : \(url.path)")
        exit(1)
    }
    return image
}

let popoverImage = loadImage("popover.png")
let hoverImage = loadImage("hover.png")
let barImage = loadImage("bar.png")
let barCompactImage = loadImage("bar-compact.png")
let onboardingImage = loadImage("onboarding.png")
let plansImage = loadImage("settings-plans.png")
let colorsImage = loadImage("settings-colors.png")
let accountsImage = loadImage("settings-accounts.png")
let accountsCommandImage = loadImage("settings-accounts-command.png")

// MARK: - Dessin

func topRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ canvas: CGSize) -> CGRect {
    CGRect(x: x, y: canvas.height - y - h, width: w, height: h)
}

func fitRect(image: CGImage, in box: CGRect) -> CGRect {
    let iw = CGFloat(image.width)
    let ih = CGFloat(image.height)
    let scale = min(box.width / iw, box.height / ih)
    let w = iw * scale
    let h = ih * scale
    return CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h)
}

func drawBackground(_ ctx: CGContext, size: CGSize, time: Double) {
    ctx.setFillColor(bg)
    ctx.fill(CGRect(origin: .zero, size: size))

    // Grille discrète.
    ctx.saveGState()
    ctx.setStrokeColor(color("#151515"))
    ctx.setLineWidth(1)
    let step: CGFloat = 80
    var x: CGFloat = 0
    while x <= size.width {
        ctx.move(to: CGPoint(x: x, y: 0))
        ctx.addLine(to: CGPoint(x: x, y: size.height))
        x += step
    }
    var y: CGFloat = 0
    while y <= size.height {
        ctx.move(to: CGPoint(x: 0, y: y))
        ctx.addLine(to: CGPoint(x: size.width, y: y))
        y += step
    }
    ctx.strokePath()
    ctx.restoreGState()

    // Halos turquoise et corail, dérive lente.
    let space = CGColorSpaceCreateDeviceRGB()
    if let glow1 = CGGradient(colorsSpace: space,
                              colors: [color("#00E5C3", alpha: 0.11), color("#00E5C3", alpha: 0)] as CFArray,
                              locations: [0, 1]) {
        let center = CGPoint(x: size.width * (0.16 + 0.02 * sin(time * 0.35)),
                             y: size.height * (0.84 + 0.02 * cos(time * 0.3)))
        ctx.drawRadialGradient(glow1, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: size.width * 0.48, options: [])
    }
    if let glow2 = CGGradient(colorsSpace: space,
                              colors: [color("#E2664B", alpha: 0.12), color("#E2664B", alpha: 0)] as CFArray,
                              locations: [0, 1]) {
        let center = CGPoint(x: size.width * (0.86 + 0.02 * cos(time * 0.28)),
                             y: size.height * (0.16 + 0.02 * sin(time * 0.32)))
        ctx.drawRadialGradient(glow2, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: size.width * 0.44, options: [])
    }
}

func drawParagraph(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor,
                   rect: CGRect, alignment: NSTextAlignment = .left,
                   lineSpacing: CGFloat = 4, kern: CGFloat = 0) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = alignment
    paragraph.lineSpacing = lineSpacing
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        .paragraphStyle: paragraph,
        .kern: kern
    ]
    let attributed = NSAttributedString(string: text, attributes: attributes)
    let setter = CTFramesetterCreateWithAttributedString(attributed)
    let path = CGPath(rect: rect, transform: nil)
    let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil)
    CTFrameDraw(frame, ctx)
}

func lineWidth(_ text: String, font: CTFont, kern: CGFloat = 0) -> CGFloat {
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        .kern: kern
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

func drawImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect, alpha: CGFloat = 1,
               shadow: Bool = true, borderColor: CGColor? = border) {
    guard alpha > 0.001 else { return }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    if shadow {
        ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 46, color: color("#000000", alpha: 0.55))
    }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: rect)
    ctx.restoreGState()
    if let borderColor {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setStrokeColor(borderColor)
        ctx.setLineWidth(1)
        ctx.stroke(rect.insetBy(dx: 0.5, dy: 0.5))
        ctx.restoreGState()
    }
}

func drawLine(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor,
              x: CGFloat, baseline: CGFloat, kern: CGFloat = 0) {
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        .kern: kern
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    ctx.saveGState()
    ctx.textPosition = CGPoint(x: x, y: baseline)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func drawChip(_ ctx: CGContext, text: String, x: CGFloat, y: CGFloat, canvas: CGSize,
              accent: CGColor = coral) {
    let f = font("Rubik-Medium", 17)
    let width = lineWidth(text, font: f) + 56
    let rect = topRect(x, y, width, 42, canvas)
    ctx.saveGState()
    ctx.setFillColor(color("#121212"))
    ctx.fill(rect)
    ctx.setStrokeColor(border)
    ctx.setLineWidth(1)
    ctx.stroke(rect.insetBy(dx: 0.5, dy: 0.5))
    ctx.setFillColor(accent)
    ctx.fill(CGRect(x: rect.minX + 14, y: rect.midY - 3, width: 6, height: 6))
    ctx.restoreGState()
    drawLine(ctx, text, font: f, color: cream, x: rect.minX + 28, baseline: canvas.height - y - 27)
}

func drawWordmark(_ ctx: CGContext, text: String, x: CGFloat, top: CGFloat, size: CGFloat,
                  canvas: CGSize, alpha: CGFloat = 1, centered: Bool = false) {
    let f = font("Unbounded-SemiBold", size)
    let width = lineWidth(text, font: f)
    let drawX = centered ? x - width / 2 : x
    let rect = topRect(drawX, top, width + 10, size * 1.5, canvas)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    drawParagraph(ctx, text, font: f, color: cream, rect: rect)
    let dotSize = max(8, size * 0.085)
    let dotX = drawX + width + size * 0.10
    let dotY = canvas.height - top - size * 0.72
    ctx.setFillColor(coral)
    ctx.fill(CGRect(x: dotX, y: dotY, width: dotSize, height: dotSize))
    ctx.restoreGState()
}

// MARK: - Éasing

func clamp01(_ value: Double) -> Double { min(max(value, 0), 1) }

func easeOutCubic(_ value: Double) -> Double {
    let x = clamp01(value)
    return 1 - pow(1 - x, 3)
}

func smoothstep(_ edge0: Double, _ edge1: Double, _ value: Double) -> Double {
    let x = clamp01((value - edge0) / (edge1 - edge0))
    return x * x * (3 - 2 * x)
}

func sceneAlpha(_ time: Double, start: Double, end: Double, fadeIn: Double = 0.5, fadeOut: Double = 0.4) -> Double {
    guard time >= start, time <= end else { return 0 }
    return min(smoothstep(start, start + fadeIn, time), 1 - smoothstep(end - fadeOut, end, time))
}

// MARK: - Visuel d'accueil

func drawHero(_ ctx: CGContext, size: CGSize) {
    drawBackground(ctx, size: size, time: 0)

    let labelFont = font("Rubik-SemiBold", 15)
    drawParagraph(ctx, "MACOS MENU BAR APP", font: labelFont, color: coral,
                  rect: topRect(110, 112, 600, 30, size), kern: 3.2)

    drawWordmark(ctx, text: "guez", x: 104, top: 146, size: 138, canvas: size)

    drawParagraph(ctx, "Your AI plans, at a glance.", font: font("Rubik-Medium", 42), color: cream,
                  rect: topRect(110, 350, 720, 60, size))
    drawParagraph(ctx,
                  "Remaining usage for RouterPlus, OpenCode Go, OpenRouter and Grok Ultra. Keys stay in the macOS Keychain.",
                  font: font("Rubik-Regular", 22), color: muted,
                  rect: topRect(110, 416, 640, 110, size), lineSpacing: 7)

    drawChip(ctx, text: "Keychain", x: 110, y: 536, canvas: size, accent: ok)
    drawChip(ctx, text: "No telemetry", x: 276, y: 536, canvas: size, accent: warning)
    drawChip(ctx, text: "Open source · MIT", x: 494, y: 536, canvas: size, accent: coral)

    // Barre des menus et panneau de survol réels.
    let barRect = topRect(110, 628, 508, 44, size)
    drawImage(ctx, barImage, in: barRect, shadow: false, borderColor: border)
    let hoverRect = topRect(110, 696, 736, 188, size)
    drawImage(ctx, hoverImage, in: hoverRect, shadow: true, borderColor: border)

    // Popover réel à droite.
    let popBox = topRect(1030, 66, 490, 768, size)
    let popRect = fitRect(image: popoverImage, in: popBox)
    drawImage(ctx, popoverImage, in: popRect, shadow: true, borderColor: border)
}

// MARK: - Scènes vidéo

let videoWidth = 1920
let videoHeight = 1080
let videoSize = CGSize(width: videoWidth, height: videoHeight)
let fps: Int32 = 30
let duration: Double = 21.0

func drawCaption(_ ctx: CGContext, title: String, subtitle: String, alpha: Double, slide: CGFloat) {
    guard alpha > 0.001 else { return }
    ctx.saveGState()
    ctx.setAlpha(CGFloat(alpha))
    drawParagraph(ctx, title, font: font("Unbounded-SemiBold", 50), color: cream,
                  rect: topRect(120, 86 + slide, 1680, 80, videoSize))
    drawParagraph(ctx, subtitle, font: font("Rubik-Regular", 26), color: muted,
                  rect: topRect(122, 172 + slide, 1680, 50, videoSize))
    ctx.restoreGState()
}

func drawVideoFrame(_ ctx: CGContext, time: Double) {
    drawBackground(ctx, size: videoSize, time: time)

    // Scène 1 : introduction.
    let introAlpha = sceneAlpha(time, start: 0.0, end: 3.2, fadeIn: 0.7, fadeOut: 0.45)
    if introAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01(time / 0.9))) * 26)
        ctx.saveGState()
        ctx.setAlpha(CGFloat(introAlpha))
        drawParagraph(ctx, "MACOS MENU BAR APP", font: font("Rubik-SemiBold", 18), color: coral,
                      rect: topRect(0, 250 + slide, 1920, 30, videoSize), alignment: .center, kern: 4)
        drawWordmark(ctx, text: "guez", x: 960, top: 300 + slide, size: 190, canvas: videoSize,
                     alpha: CGFloat(introAlpha), centered: true)
        drawParagraph(ctx, "Your AI plans, at a glance.", font: font("Rubik-Medium", 46), color: cream,
                      rect: topRect(0, 570 + slide, 1920, 70, videoSize), alignment: .center)
        drawParagraph(ctx, "Remaining usage for four providers, right in your menu bar.",
                      font: font("Rubik-Regular", 26), color: muted,
                      rect: topRect(0, 650 + slide, 1920, 50, videoSize), alignment: .center)
        let barRect = topRect(960 - 381, 760 + slide, 762, 66, videoSize)
        drawImage(ctx, barImage, in: barRect, alpha: CGFloat(introAlpha), shadow: false, borderColor: border)
        ctx.restoreGState()
    }

    // Scène 2 : barre des menus et survol.
    let hoverAlpha = sceneAlpha(time, start: 3.2, end: 6.8)
    if hoverAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - 3.2) / 0.7))) * 34)
        drawCaption(ctx, title: "Menu bar & hover",
                    subtitle: "Remaining usage at a glance. Hover for the details.",
                    alpha: hoverAlpha, slide: slide)
        let barRect = topRect(960 - 381, 286 + slide, 762, 66, videoSize)
        drawImage(ctx, barImage, in: barRect, alpha: CGFloat(hoverAlpha), shadow: false, borderColor: border)
        let hoverRect = topRect(960 - 552, 430 + slide, 1104, 282, videoSize)
        drawImage(ctx, hoverImage, in: hoverRect, alpha: CGFloat(hoverAlpha), shadow: true, borderColor: border)
    }

    // Scène 3 : popover complet.
    let popAlpha = sceneAlpha(time, start: 6.8, end: 10.8)
    if popAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - 6.8) / 0.7))) * 34)
        drawCaption(ctx, title: "Every plan in one popover",
                    subtitle: "Meters, reset times, errors and credit balance.",
                    alpha: popAlpha, slide: slide)
        ctx.saveGState()
        ctx.setAlpha(CGFloat(popAlpha))
        let items: [(String, String, CGColor)] = [
            ("RouterPlus Pass", "Monthly DeepSeek Pass", ok),
            ("OpenCode Go", "5 h · week · month windows", warning),
            ("OpenRouter", "Key or workspace limits", critical),
            ("Grok Ultra", "Weekly Ultra pool", coral)
        ]
        var y: CGFloat = 330 + slide
        for (name, detail, accent) in items {
            let rect = topRect(120, y, 640, 92, videoSize)
            ctx.setFillColor(surface)
            ctx.fill(rect)
            ctx.setStrokeColor(border)
            ctx.setLineWidth(1)
            ctx.stroke(rect.insetBy(dx: 0.5, dy: 0.5))
            ctx.setFillColor(accent)
            ctx.fill(CGRect(x: rect.minX + 24, y: rect.midY - 5, width: 10, height: 10))
            drawParagraph(ctx, name, font: font("Rubik-SemiBold", 28), color: cream,
                          rect: topRect(190, y + 16, 540, 40, videoSize))
            drawParagraph(ctx, detail, font: font("Rubik-Regular", 20), color: muted,
                          rect: topRect(190, y + 52, 540, 30, videoSize))
            y += 112
        }
        ctx.restoreGState()
        let popBox = topRect(1180, 84, 600, 930, videoSize)
        let popRect = fitRect(image: popoverImage, in: popBox)
        drawImage(ctx, popoverImage, in: popRect, alpha: CGFloat(popAlpha), shadow: true, borderColor: border)
    }

    // Scène 4 : personnalisation.
    let settingsAlpha = sceneAlpha(time, start: 10.8, end: 14.8)
    if settingsAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - 10.8) / 0.7))) * 34)
        drawCaption(ctx, title: "Make it yours",
                    subtitle: "Order, badges, thresholds, colors and refresh interval.",
                    alpha: settingsAlpha, slide: slide)
        let leftBox = topRect(160, 300 + slide, 760, 570, videoSize)
        let rightBox = topRect(1000, 300 + slide, 760, 570, videoSize)
        drawImage(ctx, plansImage, in: fitRect(image: plansImage, in: leftBox),
                  alpha: CGFloat(settingsAlpha), shadow: true, borderColor: border)
        drawImage(ctx, colorsImage, in: fitRect(image: colorsImage, in: rightBox),
                  alpha: CGFloat(settingsAlpha), shadow: true, borderColor: border)
    }

    // Scène 5 : stockage des clés.
    let accountsAlpha = sceneAlpha(time, start: 14.8, end: 18.8)
    if accountsAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - 14.8) / 0.7))) * 34)
        drawCaption(ctx, title: "Keys in the macOS Keychain",
                    subtitle: "Or environment variables, 1Password, Bitwarden, pass, any command.",
                    alpha: accountsAlpha, slide: slide)
        let leftBox = topRect(160, 300 + slide, 760, 570, videoSize)
        let rightBox = topRect(1000, 300 + slide, 760, 570, videoSize)
        drawImage(ctx, accountsImage, in: fitRect(image: accountsImage, in: leftBox),
                  alpha: CGFloat(accountsAlpha), shadow: true, borderColor: border)
        drawImage(ctx, accountsCommandImage, in: fitRect(image: accountsCommandImage, in: rightBox),
                  alpha: CGFloat(accountsAlpha), shadow: true, borderColor: border)
    }

    // Scène 6 : conclusion.
    let outroAlpha = sceneAlpha(time, start: 18.8, end: 21.0, fadeIn: 0.6, fadeOut: 0.4)
    if outroAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - 18.8) / 0.8))) * 24)
        ctx.saveGState()
        ctx.setAlpha(CGFloat(outroAlpha))
        drawWordmark(ctx, text: "guez", x: 960, top: 300 + slide, size: 170, canvas: videoSize,
                     alpha: CGFloat(outroAlpha), centered: true)
        drawParagraph(ctx, "Open source · MIT · macOS 14+", font: font("Rubik-Medium", 40), color: cream,
                      rect: topRect(0, 570 + slide, 1920, 60, videoSize), alignment: .center)
        drawParagraph(ctx, "No telemetry. No plaintext keys.", font: font("Rubik-Regular", 28), color: muted,
                      rect: topRect(0, 650 + slide, 1920, 50, videoSize), alignment: .center)
        ctx.restoreGState()
    }
}

// MARK: - Rendu PNG

func writePNG(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        print("Impossible d'écrire : \(url.path)")
        exit(1)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        print("Échec d'écriture : \(url.path)")
        exit(1)
    }
}

func renderHero() {
    let width = 1600
    let height = 900
    let space = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        print("Contexte hero impossible")
        exit(1)
    }
    drawHero(ctx, size: CGSize(width: width, height: height))
    guard let image = ctx.makeImage() else {
        print("Image hero impossible")
        exit(1)
    }
    let url = shotsDir.appendingPathComponent("hero.png")
    writePNG(image, to: url)
    print("Hero : \(url.path)")
}

func renderPoster() {
    let width = 1920
    let height = 1080
    let space = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        print("Contexte affiche impossible")
        exit(1)
    }
    drawVideoFrame(ctx, time: 8.2)
    guard let image = ctx.makeImage() else {
        print("Image affiche impossible")
        exit(1)
    }
    let url = mediaDir.appendingPathComponent("guez-demo-poster.png")
    writePNG(image, to: url)
    print("Affiche : \(url.path)")
}

// MARK: - Vidéo

func renderVideo() {
    let url = mediaDir.appendingPathComponent("guez-demo.mp4")
    try? FileManager.default.removeItem(at: url)
    guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else {
        print("AVAssetWriter impossible")
        exit(1)
    }
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: videoWidth,
        AVVideoHeightKey: videoHeight,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 8_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: 60
        ]
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: videoWidth,
            kCVPixelBufferHeightKey as String: videoHeight
        ]
    )
    writer.add(input)
    guard writer.startWriting() else {
        print("Échec du démarrage vidéo : \(writer.error?.localizedDescription ?? "inconnu")")
        exit(1)
    }
    writer.startSession(atSourceTime: .zero)

    let totalFrames = Int(duration * Double(fps))
    let space = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    for frame in 0..<totalFrames {
        autoreleasepool {
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.004)
            }
            guard let pool = adaptor.pixelBufferPool else { return }
            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess,
                  let buffer = pixelBuffer else { return }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer),
               let ctx = CGContext(data: base,
                                   width: videoWidth,
                                   height: videoHeight,
                                   bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: space,
                                   bitmapInfo: bitmapInfo) {
                let time = Double(frame) / Double(fps)
                drawVideoFrame(ctx, time: time)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let presentation = CMTime(value: Int64(frame), timescale: fps)
            adaptor.append(buffer, withPresentationTime: presentation)
        }
    }

    input.markAsFinished()
    let semaphore = DispatchSemaphore(value: 0)
    writer.finishWriting { semaphore.signal() }
    semaphore.wait()
    if writer.status == .completed {
        print("Vidéo : \(url.path) (\(totalFrames) images, \(duration) s)")
    } else {
        print("Échec vidéo : \(writer.error?.localizedDescription ?? "inconnu")")
        exit(1)
    }
}

renderHero()
renderPoster()
renderVideo()
