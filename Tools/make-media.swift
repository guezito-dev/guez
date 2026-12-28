import Foundation
import AppKit
import CoreGraphics
import CoreText
import ImageIO
import AVFoundation
import UniformTypeIdentifiers

// Generates the hero image, poster and demo video from real snapshots
// rendered by the app in demo mode.
// Usage: make-media <captures_dir> <media_dir>

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    print("Usage: make-media <captures_dir> <media_dir>")
    exit(2)
}
let shotsDir = URL(fileURLWithPath: arguments[1])
let mediaDir = URL(fileURLWithPath: arguments[2])
try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)

// MARK: - Fonts and colors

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

let ink = color("#0B0B0B")
let panel = color("#141414")
let panel2 = color("#1A1A1A")
let border = color("#262626")
let cream = color("#F4F2EA")
let muted = color("#9A9A94")
let faint = color("#8A8A82")
let coral = color("#E2664B")
let up = color("#5ECF8E")
let down = color("#F07167")

// MARK: - Images

func loadImage(_ name: String) -> CGImage {
    let url = shotsDir.appendingPathComponent(name)
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        print("Missing image: \(url.path)")
        exit(1)
    }
    return image
}

let popoverImage = loadImage("popover.png")
let hoverImage = loadImage("hover.png")
let barImage = loadImage("bar.png")
let plansImage = loadImage("settings-plans.png")
let colorsImage = loadImage("settings-colors.png")
let accountsImage = loadImage("settings-accounts.png")
let accountsCommandImage = loadImage("settings-accounts-command.png")

// MARK: - Drawing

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

func lineWidth(_ text: String, font: CTFont, kern: CGFloat = 0) -> CGFloat {
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        .kern: kern
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

func drawText(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor,
              x: CGFloat, top: CGFloat, canvas: CGSize, kern: CGFloat = 0, alpha: CGFloat = 1) {
    guard alpha > 0.001 else { return }
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        .kern: kern
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.textPosition = CGPoint(x: x, y: canvas.height - top - CTFontGetAscent(font))
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func drawCenteredText(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor,
                      centerX: CGFloat, top: CGFloat, canvas: CGSize, kern: CGFloat = 0, alpha: CGFloat = 1) {
    let width = lineWidth(text, font: font, kern: kern)
    drawText(ctx, text, font: font, color: color, x: centerX - width / 2, top: top,
             canvas: canvas, kern: kern, alpha: alpha)
}

func drawParagraph(_ ctx: CGContext, _ text: String, font: CTFont, color: CGColor,
                   rect: CGRect, alignment: NSTextAlignment = .left,
                   lineSpacing: CGFloat = 4, kern: CGFloat = 0, alpha: CGFloat = 1) {
    guard alpha > 0.001 else { return }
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
    ctx.saveGState()
    ctx.setAlpha(alpha)
    CTFrameDraw(frame, ctx)
    ctx.restoreGState()
}

func fillRect(_ ctx: CGContext, _ rect: CGRect, _ fill: CGColor) {
    ctx.setFillColor(fill)
    ctx.fill(rect)
}

func strokeRect(_ ctx: CGContext, _ rect: CGRect, _ stroke: CGColor, width: CGFloat = 1) {
    ctx.setStrokeColor(stroke)
    ctx.setLineWidth(width)
    ctx.stroke(rect.insetBy(dx: width / 2, dy: width / 2))
}

func drawFlatImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect, alpha: CGFloat = 1,
                   borderColor: CGColor? = border) {
    guard alpha > 0.001 else { return }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.interpolationQuality = .high
    ctx.draw(image, in: rect)
    ctx.restoreGState()
    if let borderColor {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        strokeRect(ctx, rect, borderColor)
        ctx.restoreGState()
    }
}

func drawSquare(_ ctx: CGContext, x: CGFloat, top: CGFloat, size: CGFloat, canvas: CGSize, fill: CGColor) {
    fillRect(ctx, topRect(x, top, size, size, canvas), fill)
}

func drawLabel(_ ctx: CGContext, _ text: String, x: CGFloat, top: CGFloat, canvas: CGSize,
               accent: CGColor = coral, alpha: CGFloat = 1) {
    drawSquare(ctx, x: x, top: top + 3, size: 9, canvas: canvas, fill: accent)
    drawText(ctx, text, font: font("Rubik-SemiBold", 15), color: muted, x: x + 20, top: top,
             canvas: canvas, kern: 2.6, alpha: alpha)
}

func drawWordmark(_ ctx: CGContext, text: String, x: CGFloat, top: CGFloat, size: CGFloat,
                  canvas: CGSize, alpha: CGFloat = 1, centered: Bool = false) {
    let f = font("Unbounded-SemiBold", size)
    let width = lineWidth(text, font: f)
    let drawX = centered ? x - width / 2 : x
    drawText(ctx, text, font: f, color: cream, x: drawX, top: top, canvas: canvas, alpha: alpha)
    let dotSize = max(8, size * 0.085)
    let dotX = drawX + width + size * 0.10
    let dotTop = top + size * 0.72 - dotSize
    ctx.saveGState()
    ctx.setAlpha(alpha)
    fillRect(ctx, topRect(dotX, dotTop, dotSize, dotSize, canvas), coral)
    ctx.restoreGState()
}

@discardableResult
func drawChip(_ ctx: CGContext, text: String, x: CGFloat, top: CGFloat, canvas: CGSize,
              accent: CGColor, alpha: CGFloat = 1) -> CGFloat {
    let f = font("Rubik-Medium", 16)
    let width = lineWidth(text, font: f) + 52
    let rect = topRect(x, top, width, 42, canvas)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    fillRect(ctx, rect, panel)
    strokeRect(ctx, rect, border)
    fillRect(ctx, topRect(x + 14, top + 17, 8, 8, canvas), accent)
    ctx.restoreGState()
    drawText(ctx, text, font: f, color: cream, x: x + 30, top: top + 11, canvas: canvas, alpha: alpha)
    return width
}

// MARK: - Easing

func clamp01(_ value: Double) -> Double { min(max(value, 0), 1) }

func easeOutCubic(_ value: Double) -> Double {
    let x = clamp01(value)
    return 1 - pow(1 - x, 3)
}

func smoothstep(_ edge0: Double, _ edge1: Double, _ value: Double) -> Double {
    let x = clamp01((value - edge0) / (edge1 - edge0))
    return x * x * (3 - 2 * x)
}

func sceneAlpha(_ time: Double, start: Double, end: Double, fadeIn: Double = 0.35, fadeOut: Double = 0.25) -> Double {
    guard time >= start, time <= end else { return 0 }
    return min(smoothstep(start, start + fadeIn, time), 1 - smoothstep(end - fadeOut, end, time))
}

// MARK: - Hero image

func drawHero(_ ctx: CGContext, size: CGSize) {
    fillRect(ctx, CGRect(origin: .zero, size: size), ink)

    drawLabel(ctx, "MACOS MENU BAR APP", x: 96, top: 92, canvas: size)
    drawWordmark(ctx, text: "guez", x: 92, top: 132, size: 150, canvas: size)

    fillRect(ctx, topRect(96, 344, 56, 4, size), coral)
    drawText(ctx, "Your AI plans, at a glance.", font: font("Rubik-Medium", 44), color: cream,
             x: 96, top: 372, canvas: size)
    drawParagraph(ctx,
                  "Remaining usage for RouterPlus, OpenCode Go, OpenRouter and Grok Ultra. Keys stay in the macOS Keychain.",
                  font: font("Rubik-Regular", 21), color: muted,
                  rect: topRect(96, 440, 600, 100, size), lineSpacing: 7)

    var chipX: CGFloat = 96
    for (text, accent) in [("Keychain", up), ("No telemetry", cream), ("Open source · MIT", coral)] {
        chipX += drawChip(ctx, text: text, x: chipX, top: 560, canvas: size, accent: accent) + 14
    }

    drawText(ctx, "MENU BAR", font: font("Rubik-SemiBold", 13), color: faint, x: 96, top: 656,
             canvas: size, kern: 2.2)
    let barRect = topRect(96, 682, 508, 44, size)
    drawFlatImage(ctx, barImage, in: barRect)

    // Vertical rule between the editorial column and the real popover.
    fillRect(ctx, topRect(932, 80, 1, 740, size), border)

    let popBox = topRect(1010, 80, 494, 740, size)
    let popRect = fitRect(image: popoverImage, in: popBox)
    drawFlatImage(ctx, popoverImage, in: popRect)

    fillRect(ctx, topRect(96, 812, 1408, 1, size), border)
    drawText(ctx, "guez · macOS menu bar app", font: font("Rubik-Regular", 15), color: faint,
             x: 96, top: 836, canvas: size)
    drawText(ctx, "Open source · MIT", font: font("Rubik-Regular", 15), color: faint,
             x: 1350, top: 836, canvas: size)
}

// MARK: - Video scenes

let videoWidth = 1920
let videoHeight = 1080
let videoSize = CGSize(width: videoWidth, height: videoHeight)
let fps: Int32 = 60
let duration: Double = 24.0
let sceneLength: Double = 4.0

func drawCaption(_ ctx: CGContext, index: String, title: String, subtitle: String,
                 alpha: Double, slide: CGFloat) {
    guard alpha > 0.001 else { return }
    let a = CGFloat(alpha)
    drawLabel(ctx, "\(index) / 06", x: 96, top: 84 + slide, canvas: videoSize, alpha: a)
    drawText(ctx, title, font: font("Unbounded-SemiBold", 50), color: cream,
             x: 96, top: 122 + slide, canvas: videoSize, alpha: a)
    drawText(ctx, subtitle, font: font("Rubik-Regular", 25), color: muted,
             x: 98, top: 204 + slide, canvas: videoSize, alpha: a)
}

func drawFooter(_ ctx: CGContext, time: Double) {
    fillRect(ctx, topRect(96, 1004, 1728, 1, videoSize), border)
    drawText(ctx, "guez · macOS menu bar app", font: font("Rubik-Regular", 15), color: faint,
             x: 96, top: 1024, canvas: videoSize)
    drawText(ctx, "Open source · MIT", font: font("Rubik-Regular", 15), color: faint,
             x: 1684, top: 1024, canvas: videoSize)
    let progress = CGFloat(clamp01(time / duration))
    fillRect(ctx, topRect(0, 1074, CGFloat(videoWidth) * progress, 4, videoSize), coral)
}

func drawVideoFrame(_ ctx: CGContext, time: Double) {
    fillRect(ctx, CGRect(origin: .zero, size: videoSize), ink)

    // Scene 1: intro.
    let introAlpha = sceneAlpha(time, start: 0.0, end: sceneLength)
    if introAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01(time / 0.8))) * 22)
        let a = CGFloat(introAlpha)
        drawLabel(ctx, "MACOS MENU BAR APP", x: 96, top: 196 + slide, canvas: videoSize, alpha: a)
        drawWordmark(ctx, text: "guez", x: 960, top: 248 + slide, size: 210, canvas: videoSize,
                     alpha: a, centered: true)
        drawCenteredText(ctx, "Your AI plans, at a glance.", font: font("Rubik-Medium", 48), color: cream,
                         centerX: 960, top: 560 + slide, canvas: videoSize, alpha: a)
        drawCenteredText(ctx, "Remaining usage for four providers, right in your menu bar.",
                         font: font("Rubik-Regular", 26), color: muted,
                         centerX: 960, top: 640 + slide, canvas: videoSize, alpha: a)
        let barRect = topRect(960 - 381, 760 + slide, 762, 66, videoSize)
        drawFlatImage(ctx, barImage, in: barRect, alpha: a)
    }

    // Scene 2: menu bar and hover.
    let hoverStart = sceneLength
    let hoverAlpha = sceneAlpha(time, start: hoverStart, end: hoverStart + sceneLength)
    if hoverAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - hoverStart) / 0.6))) * 24)
        let a = CGFloat(hoverAlpha)
        drawCaption(ctx, index: "01", title: "Menu bar & hover",
                    subtitle: "Remaining usage at a glance. Hover for the details.",
                    alpha: hoverAlpha, slide: slide)
        let barRect = topRect(960 - 381, 300 + slide, 762, 66, videoSize)
        drawFlatImage(ctx, barImage, in: barRect, alpha: a)
        let hoverRect = topRect(960 - 552, 448 + slide, 1104, 282, videoSize)
        drawFlatImage(ctx, hoverImage, in: hoverRect, alpha: a)
    }

    // Scene 3: full popover.
    let popStart = sceneLength * 2
    let popAlpha = sceneAlpha(time, start: popStart, end: popStart + sceneLength)
    if popAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - popStart) / 0.6))) * 24)
        let a = CGFloat(popAlpha)
        drawCaption(ctx, index: "02", title: "Every plan in one popover",
                    subtitle: "Meters, reset times, errors and credit balance.",
                    alpha: popAlpha, slide: slide)
        let items: [(String, String, CGColor)] = [
            ("RouterPlus Pass", "Monthly DeepSeek Pass", up),
            ("OpenCode Go", "5 h · week · month windows", cream),
            ("OpenRouter", "Key or workspace limits", down),
            ("Grok Ultra", "Weekly Ultra pool", coral)
        ]
        var y: CGFloat = 320 + slide
        for (name, detail, accent) in items {
            let rect = topRect(96, y, 700, 108, videoSize)
            ctx.saveGState()
            ctx.setAlpha(a)
            fillRect(ctx, rect, panel)
            strokeRect(ctx, rect, border)
            fillRect(ctx, topRect(120, y + 30, 10, 10, videoSize), accent)
            ctx.restoreGState()
            drawText(ctx, name, font: font("Rubik-SemiBold", 28), color: cream,
                     x: 152, top: y + 20, canvas: videoSize, alpha: a)
            drawText(ctx, detail, font: font("Rubik-Regular", 20), color: muted,
                     x: 152, top: y + 62, canvas: videoSize, alpha: a)
            y += 128
        }
        let popBox = topRect(1180, 80, 610, 900, videoSize)
        let popRect = fitRect(image: popoverImage, in: popBox)
        drawFlatImage(ctx, popoverImage, in: popRect, alpha: a)
    }

    // Scene 4: customization.
    let settingsStart = sceneLength * 3
    let settingsAlpha = sceneAlpha(time, start: settingsStart, end: settingsStart + sceneLength)
    if settingsAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - settingsStart) / 0.6))) * 24)
        let a = CGFloat(settingsAlpha)
        drawCaption(ctx, index: "03", title: "Make it yours",
                    subtitle: "Order, badges, thresholds, colors and refresh interval.",
                    alpha: settingsAlpha, slide: slide)
        let leftBox = topRect(120, 310 + slide, 800, 600, videoSize)
        let rightBox = topRect(1000, 310 + slide, 800, 600, videoSize)
        drawFlatImage(ctx, plansImage, in: fitRect(image: plansImage, in: leftBox), alpha: a)
        drawFlatImage(ctx, colorsImage, in: fitRect(image: colorsImage, in: rightBox), alpha: a)
    }

    // Scene 5: key storage.
    let accountsStart = sceneLength * 4
    let accountsAlpha = sceneAlpha(time, start: accountsStart, end: accountsStart + sceneLength)
    if accountsAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - accountsStart) / 0.6))) * 24)
        let a = CGFloat(accountsAlpha)
        drawCaption(ctx, index: "04", title: "Keys in the macOS Keychain",
                    subtitle: "Or environment variables, 1Password, Bitwarden, pass, any command.",
                    alpha: accountsAlpha, slide: slide)
        let leftBox = topRect(120, 310 + slide, 800, 600, videoSize)
        let rightBox = topRect(1000, 310 + slide, 800, 600, videoSize)
        drawFlatImage(ctx, accountsImage, in: fitRect(image: accountsImage, in: leftBox), alpha: a)
        drawFlatImage(ctx, accountsCommandImage, in: fitRect(image: accountsCommandImage, in: rightBox), alpha: a)
    }

    // Scene 6: outro.
    let outroStart = sceneLength * 5
    let outroAlpha = sceneAlpha(time, start: outroStart, end: duration)
    if outroAlpha > 0.001 {
        let slide = CGFloat((1 - easeOutCubic(clamp01((time - outroStart) / 0.7))) * 20)
        let a = CGFloat(outroAlpha)
        drawWordmark(ctx, text: "guez", x: 960, top: 268 + slide, size: 190, canvas: videoSize,
                     alpha: a, centered: true)
        drawCenteredText(ctx, "Open source · MIT · macOS 14+", font: font("Rubik-Medium", 42), color: cream,
                         centerX: 960, top: 560 + slide, canvas: videoSize, alpha: a)
        drawCenteredText(ctx, "No telemetry. No plaintext keys.", font: font("Rubik-Regular", 28), color: muted,
                         centerX: 960, top: 640 + slide, canvas: videoSize, alpha: a)
        let chipFont = font("Rubik-Medium", 16)
        let chipTexts = ["Keychain", "No telemetry", "MIT license"]
        let chipWidths = chipTexts.map { lineWidth($0, font: chipFont) + 52 }
        let total = chipWidths.reduce(0, +) + 14 * CGFloat(chipTexts.count - 1)
        var chipX = 960 - total / 2
        for (index, text) in chipTexts.enumerated() {
            let accent = [up, cream, coral][index]
            drawChip(ctx, text: text, x: chipX, top: 760 + slide, canvas: videoSize, accent: accent, alpha: a)
            chipX += chipWidths[index] + 14
        }
    }

    drawFooter(ctx, time: time)
}

// MARK: - PNG output

func writePNG(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        print("Cannot write: \(url.path)")
        exit(1)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        print("Write failed: \(url.path)")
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
        print("Cannot create hero context")
        exit(1)
    }
    drawHero(ctx, size: CGSize(width: width, height: height))
    guard let image = ctx.makeImage() else {
        print("Cannot create hero image")
        exit(1)
    }
    let url = shotsDir.appendingPathComponent("hero.png")
    writePNG(image, to: url)
    print("Hero: \(url.path)")
}

func renderPoster() {
    let width = 1920
    let height = 1080
    let space = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        print("Cannot create poster context")
        exit(1)
    }
    drawVideoFrame(ctx, time: 9.8)
    guard let image = ctx.makeImage() else {
        print("Cannot create poster image")
        exit(1)
    }
    let url = mediaDir.appendingPathComponent("guez-demo-poster.png")
    writePNG(image, to: url)
    print("Poster: \(url.path)")
}

// MARK: - Video

func renderVideo() {
    let url = mediaDir.appendingPathComponent("guez-demo.mp4")
    try? FileManager.default.removeItem(at: url)
    guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else {
        print("Cannot create AVAssetWriter")
        exit(1)
    }
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: videoWidth,
        AVVideoHeightKey: videoHeight,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 8_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: 120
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
        print("Cannot start video: \(writer.error?.localizedDescription ?? "unknown")")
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
        print("Video: \(url.path) (\(totalFrames) frames, \(duration) s)")
    } else {
        print("Video failed: \(writer.error?.localizedDescription ?? "unknown")")
        exit(1)
    }
}

renderHero()
renderPoster()
renderVideo()
