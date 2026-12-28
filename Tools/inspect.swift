import Foundation
import AppKit
import Vision

func ocr(_ path: String) -> Int32 {
    guard let image = NSImage(contentsOfFile: path),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("Image illisible : \(path)")
        return 1
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["fr-FR", "en-US"]
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
    do {
        try handler.perform([request])
    } catch {
        print("Échec Vision : \(error.localizedDescription)")
        return 1
    }
    let observations = (request.results ?? []).sorted { a, b in
        let ay = a.boundingBox.midY, by = b.boundingBox.midY
        if abs(ay - by) > 0.012 { return ay > by }
        return a.boundingBox.minX < b.boundingBox.minX
    }
    for observation in observations {
        if let candidate = observation.topCandidates(1).first {
            let box = observation.boundingBox
            print(String(format: "[x=%.2f y=%.2f w=%.2f h=%.2f conf=%.2f] %@",
                         box.minX, box.minY, box.width, box.height, candidate.confidence, candidate.string))
        }
    }
    return 0
}

func inspectColors(_ path: String) -> Int32 {
    guard let image = NSImage(contentsOfFile: path),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("Image illisible : \(path)")
        return 1
    }
    let width = cg.width, height = cg.height
    // Conversion explicite vers sRGB : les captures SwiftUI sont en Display P3.
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: srgb,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let raw = ctx.data else { return 1 }
    let pixels = raw.bindMemory(to: UInt8.self, capacity: width * height * 4)
    let targets: [(String, (Double, Double, Double))] = [
        ("turquoise", (0x00 / 255.0, 0xE5 / 255.0, 0xC3 / 255.0)),
        ("jaune", (0xFF / 255.0, 0xD6 / 255.0, 0x0A / 255.0)),
        ("magenta", (0xFF / 255.0, 0x2E / 255.0, 0x88 / 255.0)),
        ("gris", (0x8E / 255.0, 0x8E / 255.0, 0x88 / 255.0))
    ]
    var counts = [String: Int]()
    var minX = [String: Int](), maxX = [String: Int](), minY = [String: Int](), maxY = [String: Int]()
    for (name, _) in targets { counts[name] = 0; minX[name] = width; maxX[name] = -1; minY[name] = height; maxY[name] = -1 }
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            let a = Double(pixels[offset + 3]) / 255.0
            if a < 0.85 { continue }
            let r = Double(pixels[offset]) / 255.0
            let g = Double(pixels[offset + 1]) / 255.0
            let b = Double(pixels[offset + 2]) / 255.0
            for (name, target) in targets {
                let d = abs(r - target.0) + abs(g - target.1) + abs(b - target.2)
                if d < 0.16 {
                    counts[name, default: 0] += 1
                    minX[name] = min(minX[name] ?? x, x)
                    maxX[name] = max(maxX[name] ?? x, x)
                    minY[name] = min(minY[name] ?? y, y)
                    maxY[name] = max(maxY[name] ?? y, y)
                }
            }
        }
    }
    print("Image \(width)x\(height) px : \(path)")
    for (name, _) in targets {
        let c = counts[name] ?? 0
        if c > 0 {
            print("  \(name) (#hex cible) : \(c) pixels, x \(minX[name]!)...\(maxX[name]!), y \(minY[name]!)...\(maxY[name]!)")
        } else {
            print("  \(name) (#hex cible) : 0 pixel")
        }
    }
    return 0
}

func ascii(_ path: String, columns: Int) -> Int32 {
    guard let image = NSImage(contentsOfFile: path),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("Image illisible : \(path)")
        return 1
    }
    let rep = NSBitmapImageRep(cgImage: cg)
    let w = rep.pixelsWide, h = rep.pixelsHigh
    let rows = max(1, Int(Double(columns) * Double(h) / Double(w) * 0.5))
    let chars = Array(" .:-=+*#%@")
    print("\(path) \(w)x\(h)")
    for r in 0..<rows {
        var line = ""
        for c in 0..<columns {
            let x = min(w - 1, Int((Double(c) + 0.5) * Double(w) / Double(columns)))
            let y = min(h - 1, Int((Double(r) + 0.5) * Double(h) / Double(rows)))
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { line.append(" "); continue }
            let lum = 0.2126 * Double(color.redComponent) + 0.7152 * Double(color.greenComponent) + 0.0722 * Double(color.blueComponent)
            let coverage = Double(color.alphaComponent) * (1.0 - lum * 0.85)
            let idx = min(chars.count - 1, max(0, Int(coverage * Double(chars.count - 1) + 0.5)))
            line.append(chars[idx])
        }
        print(line)
    }
    return 0
}

let args = Array(CommandLine.arguments.dropFirst())
guard let mode = args.first, args.count >= 2 else {
    print("Usage : inspect ocr <image> | inspect colors <image> | inspect ascii <image> [colonnes]")
    exit(2)
}
let code: Int32
if mode == "ocr" {
    code = ocr(args[1])
} else if mode == "colors" {
    code = inspectColors(args[1])
} else if mode == "ascii" {
    code = ascii(args[1], columns: args.count > 2 ? (Int(args[2]) ?? 32) : 32)
} else {
    print("Mode inconnu : \(mode)")
    code = 2
}
exit(code)
