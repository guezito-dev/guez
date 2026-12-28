import Foundation
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Convertit des logos sources en icônes monochromes (noir + alpha) pour la barre des menus.
// Usage : make-icons <dossier_sortie> <nom>=<chemin> [...]
// Fond transparent majoritaire : le glyphe est l'alpha. Fond opaque : le glyphe est l'encre sombre.

struct RGBAImage {
    var width: Int
    var height: Int
    var pixels: [UInt8] // RGBA prémultiplié, ligne 0 en bas (origine CoreGraphics)
}

func loadRGBA(_ path: String) -> RGBAImage? {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    let w = cg.width, h = cg.height
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    let space = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    let ok = pixels.withUnsafeMutableBytes { raw -> Bool in
        guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: space, bitmapInfo: info) else { return false }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return ok ? RGBAImage(width: w, height: h, pixels: pixels) : nil
}

func writePNG(_ input: RGBAImage, to path: String) -> Bool {
    var image = input
    let space = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    let ok = image.pixels.withUnsafeMutableBytes { raw -> Bool in
        guard let ctx = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space,
                                  bitmapInfo: info),
              let cg = ctx.makeImage() else { return false }
        guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                                         UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, cg, nil)
        return CGImageDestinationFinalize(dest)
    }
    return ok
}

func makeIcon(source: String, output: String, mode: String, size: Int = 64) -> Bool {
    guard let img = loadRGBA(source) else {
        print("Source illisible : \(source)")
        return false
    }
    let w = img.width, h = img.height
    var alpha = [Double](repeating: 0, count: w * h)

    for i in 0..<(w * h) {
        let r = Double(img.pixels[i * 4]) / 255.0
        let g = Double(img.pixels[i * 4 + 1]) / 255.0
        let b = Double(img.pixels[i * 4 + 2]) / 255.0
        let a = Double(img.pixels[i * 4 + 3]) / 255.0
        let inv = a > 0.001 ? 1.0 / a : 0
        let lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) * inv
        let value: Double
        switch mode {
        case "alpha":
            value = a
        case "light":
            // Glyphe clair sur fond sombre : on garde la luminance haute.
            value = a * max(0, min(1, (lum - 0.30) / 0.45))
        default:
            // Glyphe sombre sur fond clair : on garde la luminance basse.
            value = a * max(0, min(1, (0.72 - lum) / 0.45))
        }
        alpha[i] = value
    }

    var minX = w, maxX = -1, minY = h, maxY = -1
    for y in 0..<h {
        for x in 0..<w where alpha[y * w + x] > 0.15 {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    guard maxX >= minX, maxY >= minY else {
        print("Aucune encre détectée : \(source) (mode \(mode))")
        return false
    }
    let cropW = maxX - minX + 1, cropH = maxY - minY + 1
    let side = max(cropW, cropH)
    let padding = max(1, Int(Double(side) * 0.06))
    let canvas = side + padding * 2
    let scale = Double(size) / Double(canvas)
    let offsetX = (canvas - cropW) / 2
    let offsetY = (canvas - cropH) / 2

    var out = RGBAImage(width: size, height: size, pixels: [UInt8](repeating: 0, count: size * size * 4))
    for oy in 0..<size {
        for ox in 0..<size {
            let cx = (Double(ox) + 0.5) / scale - 0.5
            let cy = (Double(oy) + 0.5) / scale - 0.5
            let sx = Int(floor(cx)) - offsetX + minX
            let sy = Int(floor(cy)) - offsetY + minY
            var value = 0.0
            if sx >= 0, sx < w, sy >= 0, sy < h {
                let fx = cx - floor(cx), fy = cy - floor(cy)
                let x0 = sx, y0 = sy, x1 = min(w - 1, sx + 1), y1 = min(h - 1, sy + 1)
                let v00 = alpha[y0 * w + x0], v10 = alpha[y0 * w + x1]
                let v01 = alpha[y1 * w + x0], v11 = alpha[y1 * w + x1]
                value = v00 * (1 - fx) * (1 - fy) + v10 * fx * (1 - fy) + v01 * (1 - fx) * fy + v11 * fx * fy
            }
            let a = UInt8(max(0, min(255, (value * 255).rounded())))
            let idx = (oy * size + ox) * 4
            out.pixels[idx] = 0
            out.pixels[idx + 1] = 0
            out.pixels[idx + 2] = 0
            out.pixels[idx + 3] = a
        }
    }

    guard writePNG(out, to: output) else {
        print("Écriture impossible : \(output)")
        return false
    }
    print("Icône : \(output) (\(size)x\(size), source \(w)x\(h), mode \(mode), encre \(cropW)x\(cropH))")
    return true
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    print("Usage : make-icons <dossier_sortie> [--mode light|dark|alpha] <nom>=<chemin> [...]")
    exit(2)
}
let outDir = args[0]
var mode = "light"
var pairs: [String] = []
var index = 1
while index < args.count {
    if args[index] == "--mode", index + 1 < args.count {
        mode = args[index + 1]
        index += 2
    } else {
        pairs.append(args[index])
        index += 1
    }
}
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var ok = true
for pair in pairs {
    let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
    guard parts.count == 2 else { continue }
    ok = makeIcon(source: parts[1], output: outDir + "/" + parts[0] + ".png", mode: mode) && ok
}
exit(ok ? 0 : 1)
