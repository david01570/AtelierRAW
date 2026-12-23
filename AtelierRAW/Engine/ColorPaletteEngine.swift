import UIKit
import CoreGraphics

/// Fast dominant color palette extractor (5 distinct harmonious swatches) + aesthetic palette card banner renderer.
enum ColorPaletteEngine {
    static func extractPalette(from image: UIImage, count: Int = 5) -> [PaletteSwatch] {
        guard let cg = image.cgImage else { return [] }
        let sample = 64
        let bytesPerRow = sample * 4
        var pixels = [UInt8](repeating: 0, count: sample * bytesPerRow)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: sample,
            height: sample,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sample, height: sample))

        // Quantize into 5x5x5 RGB buckets for instant, deterministic clustering
        struct Bucket {
            var count: Int = 0
            var rSum: Double = 0
            var gSum: Double = 0
            var bSum: Double = 0
        }
        var buckets: [Int: Bucket] = [:]
        let total = sample * sample

        for i in 0..<total {
            let idx = i * 4
            let r = Double(pixels[idx]) / 255.0
            let g = Double(pixels[idx + 1]) / 255.0
            let b = Double(pixels[idx + 2]) / 255.0

            let rq = min(4, Int(r * 5.0))
            let gq = min(4, Int(g * 5.0))
            let bq = min(4, Int(b * 5.0))
            let key = rq * 25 + gq * 5 + bq

            var bucket = buckets[key] ?? Bucket()
            bucket.count += 1
            bucket.rSum += r
            bucket.gSum += g
            bucket.bSum += b
            buckets[key] = bucket
        }

        let sorted = buckets.values.sorted { $0.count > $1.count }
        var picked: [PaletteSwatch] = []

        for b in sorted {
            let r = b.rSum / Double(b.count)
            let g = b.gSum / Double(b.count)
            let bl = b.bSum / Double(b.count)

            // Keep swatches visually distinct from already selected ones
            let isTooClose = picked.contains { s in
                let dist = sqrt(pow(s.red - r, 2) + pow(s.green - g, 2) + pow(s.blue - bl, 2))
                return dist < 0.22
            }
            if isTooClose && sorted.count > count { continue }

            let hex = String(
                format: "#%02X%02X%02X",
                Int(round(r * 255)),
                Int(round(g * 255)),
                Int(round(bl * 255))
            )
            picked.append(PaletteSwatch(hex: hex, red: r, green: g, blue: bl, weight: Double(b.count) / Double(total)))
            if picked.count >= count { break }
        }

        return picked
    }

    /// Appends an aesthetic 5-swatch color palette footer banner under the photo (ideal for print/portfolio shares).
    static func applyPaletteBanner(to image: UIImage, swatches: [PaletteSwatch]) -> UIImage {
        guard !swatches.isEmpty else { return image }
        let size = image.size
        let shortSide = min(size.width, size.height)
        let bannerHeight = round(shortSide * 0.14)
        let outSize = CGSize(width: size.width, height: size.height + bannerHeight)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: outSize, format: format)

        return renderer.image { ctx in
            // Dark studio footer strip
            UIColor(red: 0.06, green: 0.06, blue: 0.075, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: outSize))

            image.draw(in: CGRect(origin: .zero, size: size))

            let padX = round(size.width * 0.04)
            let gap = round(shortSide * 0.018)
            let usableW = size.width - padX * 2 - gap * CGFloat(max(0, swatches.count - 1))
            let swatchW = usableW / CGFloat(swatches.count)
            let swatchH = bannerHeight * 0.44
            let swatchY = size.height + bannerHeight * 0.18
            let font = UIFont.monospacedSystemFont(ofSize: max(11, shortSide * 0.018), weight: .semibold)

            for (i, sw) in swatches.enumerated() {
                let x = padX + CGFloat(i) * (swatchW + gap)
                let rect = CGRect(x: x, y: swatchY, width: swatchW, height: swatchH)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: max(4, swatchH * 0.18))
                sw.uiColor.setFill()
                path.fill()

                let label = NSAttributedString(string: sw.hex, attributes: [
                    .font: font,
                    .foregroundColor: UIColor.white.withAlphaComponent(0.75)
                ])
                let ls = label.size()
                label.draw(at: CGPoint(x: rect.midX - ls.width / 2, y: rect.maxY + bannerHeight * 0.08))
            }
        }
    }
}
