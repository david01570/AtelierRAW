import CoreImage
import CoreGraphics
import UIKit

/// Real on-device Clone Stamp renderer, Zebra clipping warning overlay, and Gallery/Polaroid EXIF Frame renderer.
enum RetouchEngine {
    // MARK: - Clone Stamp (Feathered Texture Cloning)

    static func applyCloneStamp(to image: CIImage, strokes: [CloneStampStroke], context: CIContext) -> CIImage {
        guard !strokes.isEmpty else { return image }
        let extent = image.extent.integral
        guard extent.width > 4, extent.height > 4 else { return image }

        let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        guard let srcCG = context.createCGImage(normalized, from: CGRect(origin: .zero, size: extent.size)) else {
            return image
        }

        let size = extent.size
        let shortSide = min(size.width, size.height)
        let width = Int(size.width)
        let height = Int(size.height)
        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

        guard let outCtx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }

        let fullRect = CGRect(origin: .zero, size: size)
        outCtx.draw(srcCG, in: fullRect)

        // Work in top-left coordinates to match normalized stroke points
        outCtx.translateBy(x: 0, y: size.height)
        outCtx.scaleBy(x: 1, y: -1)

        // Pre-flip source snapshot into top-left space once
        guard let topLeftSrcCG = makeTopLeftCopy(of: srcCG, size: size, colorSpace: colorSpace) else {
            return image
        }

        for stroke in strokes {
            guard let firstDest = stroke.points.first else { continue }
            let radius = max(4, stroke.relativeRadius * shortSide)
            let dOffsetX = (stroke.sourcePoint.x - firstDest.x) * size.width
            let dOffsetY = (stroke.sourcePoint.y - firstDest.y) * size.height

            let stampSize = CGSize(width: radius * 2, height: radius * 2)
            let sampledPoints = resamplePoints(stroke.points, step: max(2, radius * 0.35), size: size)

            for pt in sampledPoints {
                let destRect = CGRect(x: pt.x - radius, y: pt.y - radius, width: stampSize.width, height: stampSize.height)
                let srcRect = CGRect(x: pt.x + dOffsetX - radius, y: pt.y + dOffsetY - radius, width: stampSize.width, height: stampSize.height)

                guard let patchCG = cropFeatheredPatch(
                    from: topLeftSrcCG,
                    imageSize: size,
                    srcRect: srcRect,
                    radius: radius,
                    opacity: stroke.opacity,
                    colorSpace: colorSpace
                ) else {
                    continue
                }
                outCtx.draw(patchCG, in: destRect)
            }
        }

        guard let resultCG = outCtx.makeImage() else { return image }
        return CIImage(cgImage: resultCG).transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
    }

    private static func makeTopLeftCopy(of cgImage: CGImage, size: CGSize, colorSpace: CGColorSpace) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: Int(size.width) * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cgImage, in: CGRect(origin: .zero, size: size))
        return ctx.makeImage()
    }

    private static func resamplePoints(_ normalized: [CGPoint], step: CGFloat, size: CGSize) -> [CGPoint] {
        guard let first = normalized.first else { return [] }
        var result: [CGPoint] = [CGPoint(x: first.x * size.width, y: first.y * size.height)]
        var last = result[0]
        for npt in normalized.dropFirst() {
            let cur = CGPoint(x: npt.x * size.width, y: npt.y * size.height)
            let dx = cur.x - last.x
            let dy = cur.y - last.y
            let dist = hypot(dx, dy)
            if dist >= step {
                let count = max(1, Int(floor(dist / step)))
                for i in 1...count {
                    let t = CGFloat(i) / CGFloat(count)
                    result.append(CGPoint(x: last.x + dx * t, y: last.y + dy * t))
                }
                last = cur
            }
        }
        return result
    }

    private static func cropFeatheredPatch(
        from source: CGImage,
        imageSize: CGSize,
        srcRect: CGRect,
        radius: CGFloat,
        opacity: CGFloat,
        colorSpace: CGColorSpace
    ) -> CGImage? {
        let side = max(4, Int(ceil(radius * 2)))
        guard let patchCtx = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Draw offset portion of source image
        let clampedOriginX = max(0, min(imageSize.width - CGFloat(side), srcRect.origin.x))
        let clampedOriginY = max(0, min(imageSize.height - CGFloat(side), srcRect.origin.y))
        let safeCrop = CGRect(x: clampedOriginX, y: clampedOriginY, width: CGFloat(side), height: CGFloat(side))
        guard let cropped = source.cropping(to: safeCrop) else { return nil }

        patchCtx.setAlpha(opacity)
        patchCtx.draw(cropped, in: CGRect(x: 0, y: 0, width: side, height: side))

        // Mask with soft radial gradient (destinationIn)
        patchCtx.setBlendMode(.destinationIn)
        patchCtx.setAlpha(1.0)
        let center = CGPoint(x: CGFloat(side) * 0.5, y: CGFloat(side) * 0.5)
        let gradColors = [
            UIColor.white.withAlphaComponent(1.0).cgColor,
            UIColor.white.withAlphaComponent(0.92).cgColor,
            UIColor.white.withAlphaComponent(0.0).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gradColors, locations: [0.0, 0.55, 1.0]) {
            patchCtx.drawRadialGradient(
                grad,
                startCenter: center, startRadius: 0,
                endCenter: center, endRadius: CGFloat(side) * 0.5,
                options: [.drawsAfterEndLocation]
            )
        }
        return patchCtx.makeImage()
    }

    // MARK: - Highlight & Shadow Clipping Warning Overlay (Zebra)

    /// Returns a transparent overlay highlighting blown highlights (red, >= 250/255)
    /// and crushed shadows (blue, <= 4/255) for Lightroom-style exposure proofing.
    static func renderClippingOverlay(from previewImage: UIImage) -> UIImage? {
        guard let cgImage = previewImage.cgImage else { return nil }
        let maxDim = 480.0
        let scale = min(1.0, maxDim / max(Double(cgImage.width), Double(cgImage.height)))
        let w = max(1, Int(round(Double(cgImage.width) * scale)))
        let h = max(1, Int(round(Double(cgImage.height) * scale)))
        let bytesPerRow = w * 4
        var src = [UInt8](repeating: 0, count: h * bytesPerRow)
        var dst = [UInt8](repeating: 0, count: h * bytesPerRow)

        let cs = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(data: &src, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: cs, bitmapInfo: bitmapInfo) else {
            return nil
        }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        let pixelCount = w * h
        for i in 0..<pixelCount {
            let idx = i * 4
            let r = src[idx]
            let g = src[idx + 1]
            let b = src[idx + 2]
            if r >= 250 || g >= 250 || b >= 250 {
                // Blown highlight warning: vivid red
                dst[idx] = 255
                dst[idx + 1] = 45
                dst[idx + 2] = 45
                dst[idx + 3] = 200
            } else if r <= 4 && g <= 4 && b <= 4 {
                // Crushed shadow warning: vivid blue
                dst[idx] = 40
                dst[idx + 1] = 125
                dst[idx + 2] = 255
                dst[idx + 3] = 200
            }
        }

        guard let outCtx = CGContext(data: &dst, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: cs, bitmapInfo: bitmapInfo),
              let outCG = outCtx.makeImage() else {
            return nil
        }
        return UIImage(cgImage: outCG)
    }

    // MARK: - Gallery Frame & EXIF Watermark

    static func applyFrame(
        to image: UIImage,
        settings: FrameSettings,
        document: ImageDocument
    ) -> UIImage {
        guard settings.isActive else { return image }
        let srcSize = image.size
        let shortSide = min(srcSize.width, srcSize.height)
        let border = settings.style == .none ? 0 : round(shortSide * CGFloat(max(0.01, min(0.12, settings.borderWidthFraction))))
        let bottomExtra: CGFloat = (settings.style == .polaroidEXIF) ? round(shortSide * 0.14) : 0

        let outSize = CGSize(width: srcSize.width + border * 2, height: srcSize.height + border * 2 + bottomExtra)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: outSize, format: format)

        return renderer.image { ctx in
            let bgColor: UIColor
            let textColor: UIColor
            let subTextColor: UIColor

            switch settings.style {
            case .none, .studioDark:
                bgColor = UIColor(red: 0.06, green: 0.06, blue: 0.075, alpha: 1.0)
                textColor = UIColor.white.withAlphaComponent(0.92)
                subTextColor = UIColor.white.withAlphaComponent(0.55)
            case .galleryWhite, .polaroidEXIF:
                bgColor = UIColor(red: 0.975, green: 0.972, blue: 0.965, alpha: 1.0)
                textColor = UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1.0)
                subTextColor = UIColor(red: 0.42, green: 0.42, blue: 0.46, alpha: 1.0)
            }

            if settings.style != .none {
                bgColor.setFill()
                ctx.fill(CGRect(origin: .zero, size: outSize))
            }

            let photoRect = CGRect(x: border, y: border, width: srcSize.width, height: srcSize.height)
            image.draw(in: photoRect)

            // Polaroid EXIF caption bar
            if settings.style == .polaroidEXIF && (settings.showEXIF || !settings.watermarkText.isEmpty) {
                let captionY = photoRect.maxY + (bottomExtra + border) * 0.22
                let titleText = settings.watermarkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (document.cameraModel ?? "AtelierRAW Studio")
                    : settings.watermarkText

                let titleFont = UIFont.systemFont(ofSize: max(16, shortSide * 0.032), weight: .bold)
                let titleAttr: [NSAttributedString.Key: Any] = [.font: titleFont, .foregroundColor: textColor]
                let titleStr = NSAttributedString(string: titleText, attributes: titleAttr)
                let tSize = titleStr.size()
                titleStr.draw(at: CGPoint(x: (outSize.width - tSize.width) / 2, y: captionY))

                if settings.showEXIF {
                    let parts = [document.focalLength, document.aperture, document.shutterSpeed, document.iso]
                        .compactMap { $0 }
                    let exifLine = parts.isEmpty ? "\(document.formatLabel) · \(document.bitDepth)-bit" : parts.joined(separator: "  ·  ")
                    let subFont = UIFont.monospacedSystemFont(ofSize: max(12, shortSide * 0.020), weight: .medium)
                    let subAttr: [NSAttributedString.Key: Any] = [.font: subFont, .foregroundColor: subTextColor]
                    let subStr = NSAttributedString(string: exifLine, attributes: subAttr)
                    let sSize = subStr.size()
                    subStr.draw(at: CGPoint(x: (outSize.width - sSize.width) / 2, y: captionY + tSize.height + shortSide * 0.012))
                }
            } else if !settings.watermarkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Subtle corner watermark on photo when not using Polaroid EXIF layout
                let wm = settings.watermarkText.trimmingCharacters(in: .whitespacesAndNewlines)
                let wmFont = UIFont.systemFont(ofSize: max(14, shortSide * 0.026), weight: .semibold)
                let shadow = NSShadow()
                shadow.shadowColor = UIColor.black.withAlphaComponent(0.6)
                shadow.shadowBlurRadius = 4
                shadow.shadowOffset = CGSize(width: 0, height: 1)
                let wmAttr: [NSAttributedString.Key: Any] = [
                    .font: wmFont,
                    .foregroundColor: UIColor.white.withAlphaComponent(0.84),
                    .shadow: shadow
                ]
                let str = NSAttributedString(string: wm, attributes: wmAttr)
                let sz = str.size()
                let pad = max(14, shortSide * 0.03)
                str.draw(at: CGPoint(x: photoRect.maxX - sz.width - pad, y: photoRect.maxY - sz.height - pad))
            }
        }
    }
}
