import CoreImage
import Vision
import UIKit
import CoreGraphics

enum AIEngineError: LocalizedError {
    case subjectNotFound
    case maskGenerationFailed

    var errorDescription: String? {
        switch self {
        case .subjectNotFound:
            return "Aucun sujet principal détecté dans cette photo."
        case .maskGenerationFailed:
            return "Impossible de générer le masque IA pour cette image."
        }
    }
}

/// On-device Apple Vision & CoreImage AI processing (100% offline, private).
enum AIEngine {
    // MARK: - Auto Horizon Detection (Vision)

    /// Detects the dominant horizon tilt angle in degrees (clamped to -45°...+45°).
    static func detectHorizonAngleDegrees(for ciImage: CIImage, context: CIContext) throws -> Double {
        let extent = ciImage.extent
        guard !extent.isEmpty else { throw AIEngineError.maskGenerationFailed }
        let normalized = ciImage.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        guard let cgImage = context.createCGImage(normalized, from: normalized.extent) else {
            throw AIEngineError.maskGenerationFailed
        }
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        let request = VNDetectHorizonRequest()
        try handler.perform([request])
        guard let obs = request.results?.first else {
            return 0.0
        }
        let degrees = Double(obs.angle) * 180.0 / .pi
        // Keep within straighten wheel range
        return max(-45.0, min(45.0, -degrees))
    }

    // MARK: - Foreground / Background Cutout Mask (iOS 17 Vision)

    static func generateForegroundMask(for ciImage: CIImage, context: CIContext) throws -> CIImage {
        let extent = ciImage.extent
        guard !extent.isEmpty else {
            throw AIEngineError.maskGenerationFailed
        }

        // Normalize origin to (0,0) for Vision coordinate alignment
        let normalized = ciImage.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        guard let cgImage = context.createCGImage(normalized, from: normalized.extent) else {
            throw AIEngineError.maskGenerationFailed
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        // Primary: general subject instance segmentation (iOS 17+)
        do {
            let request = VNGenerateForegroundInstanceMaskRequest()
            try handler.perform([request])
            if let observation = request.results?.first, !observation.allInstances.isEmpty {
                let maskBuffer = try observation.generateScaledMaskForImage(
                    forInstances: observation.allInstances,
                    from: handler
                )
                let maskImage = CIImage(cvPixelBuffer: maskBuffer)
                return alignMask(maskImage, to: normalized.extent)
            }
        } catch {
            // Fall through to person segmentation fallback
        }

        // Fallback: accurate person segmentation
        let personRequest = VNGeneratePersonSegmentationRequest()
        personRequest.qualityLevel = .accurate
        personRequest.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try handler.perform([personRequest])

        guard let result = personRequest.results?.first else {
            throw AIEngineError.subjectNotFound
        }

        let rawMask = CIImage(cvPixelBuffer: result.pixelBuffer)
        return alignMask(rawMask, to: normalized.extent)
    }

    private static func alignMask(_ mask: CIImage, to targetExtent: CGRect) -> CIImage {
        guard mask.extent.width > 0, mask.extent.height > 0 else { return mask }
        let scaleX = targetExtent.width / mask.extent.width
        let scaleY = targetExtent.height / mask.extent.height
        return mask
            .transformed(by: CGAffineTransform(translationX: -mask.extent.origin.x, y: -mask.extent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            .cropped(to: targetExtent)
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.7])
            .cropped(to: targetExtent)
    }

    // MARK: - AI Auto Enhance

    /// Analyzes the image with Apple's on-device auto-enhancement engine and maps results
    /// onto editable sliders so the user keeps full non-destructive control.
    static func computeAutoEnhance(for image: CIImage, current: EditState) -> EditState {
        var next = current
        let extent = image.extent
        let maxSide = max(extent.width, extent.height)
        let sample: CIImage
        if maxSide > 640 {
            let scale = 640.0 / maxSide
            sample = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            sample = image
        }

        let filters = sample.autoAdjustmentFilters(options: [
            .enhance: true,
            .redEye: false
        ])

        var appliedSomething = false
        for filter in filters {
            switch filter.name {
            case "CIVibrance":
                if let amount = filter.value(forKey: "inputAmount") as? Double {
                    next.vibrance = clamp(amount * 0.85, -0.6, 0.75)
                    appliedSomething = true
                }
            case "CIHighlightShadowAdjust":
                if let highlight = filter.value(forKey: "inputHighlightAmount") as? Double {
                    next.highlights = clamp((highlight - 1.0) * 1.1, -0.7, 0.5)
                    appliedSomething = true
                }
                if let shadow = filter.value(forKey: "inputShadowAmount") as? Double {
                    next.shadows = clamp(shadow * 0.75, -0.5, 0.75)
                    appliedSomething = true
                }
            case "CIExposureAdjust":
                if let ev = filter.value(forKey: kCIInputEVKey) as? Double {
                    next.exposure = clamp(ev, -1.2, 1.2)
                    appliedSomething = true
                }
            case "CIToneCurve":
                next.contrast = clamp(max(next.contrast, 0.12), -0.5, 0.6)
                appliedSomething = true
            case "CIFaceBalance":
                next.temperature = clamp(next.temperature + 4, -40, 40)
                appliedSomething = true
            default:
                break
            }
        }

        if !appliedSomething {
            // Balanced photographic baseline if image is already well exposed
            next.contrast = clamp(next.contrast + 0.14, -1, 1)
            next.vibrance = clamp(next.vibrance + 0.22, -1, 1)
            next.highlights = clamp(next.highlights - 0.18, -1, 1)
            next.shadows = clamp(next.shadows + 0.18, -1, 1)
        }

        // Subtle finishing punch for clean crisp look
        next.clarity = clamp(max(next.clarity, 0.12), -1, 1)
        next.sharpness = clamp(max(next.sharpness, 0.22), 0, 2)
        return next
    }

    // MARK: - Magic Eraser (Multi-Pass Edge-Diffusion Inpainting)

    /// Removes brushed objects by building a feathered mask and iteratively filling masked pixels
    /// with multi-scale blurred surrounding texture from outside the mask boundary.
    static func applyMagicEraser(to image: CIImage, strokes: [EraserStroke]) -> CIImage {
        guard !strokes.isEmpty else { return image }
        let extent = image.extent
        guard extent.width > 4, extent.height > 4 else { return image }

        let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        let maskRect = normalized.extent
        guard let rawMask = renderEraserMask(strokes: strokes, size: maskRect.size) else {
            return image
        }

        let maxRelative = strokes.map { $0.relativeRadius }.max() ?? 0.05
        let maxRadius = max(8.0, min(68.0, maxRelative * min(maskRect.width, maskRect.height) * 2.2))

        // Build progressively dilated/diffused fill using surrounding unmasked pixels.
        // Multiplying by inverse mask ensures erased object colors do NOT bleed into the fill.
        let inverseMask = rawMask.applyingFilter("CIColorInvert")
        let validSource = normalized.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: maskRect),
            kCIInputMaskImageKey: inverseMask
        ])

        var accumulatedFill = validSource
        let radii: [CGFloat] = [maxRadius * 0.22, maxRadius * 0.45, maxRadius * 0.85, maxRadius * 1.4]

        for radius in radii {
            let blurred = accumulatedFill
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
                .cropped(to: maskRect)

            // Re-normalize premultiplied alpha so transparent holes become opaque blended colors
            let boosted = blurred.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 3.2),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])

            let unpremultiplied = boosted.applyingFilter("CIUnpremultiplyAlpha")
            let holeFiller = unpremultiplied.cropped(to: maskRect)

            accumulatedFill = validSource.applyingFilter("CISourceOverCompositing", parameters: [
                kCIInputBackgroundImageKey: holeFiller
            ]).cropped(to: maskRect)
        }

        // Feather the final mask slightly so edges integrate seamlessly
        let featheredMask = rawMask
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(2.0, maxRadius * 0.14)])
            .cropped(to: maskRect)

        // Blend subtle fine grain over patched region to match photo micro-texture
        let microNoise = CIFilter(name: "CIRandomGenerator")?.outputImage?
            .cropped(to: maskRect)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.025, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0.025, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0.025, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.08),
                "inputBiasVector": CIVector(x: 0.4875, y: 0.4875, z: 0.4875, w: 0)
            ])

        var texturedFill = accumulatedFill
        if let noise = microNoise {
            texturedFill = noise.applyingFilter("CIOverlayBlendMode", parameters: [
                kCIInputBackgroundImageKey: accumulatedFill
            ]).cropped(to: maskRect)
        }

        let blended = texturedFill.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: normalized,
            kCIInputMaskImageKey: featheredMask
        ]).cropped(to: maskRect)

        return blended.transformed(by: CGAffineTransform(translationX: extent.origin.x, y: extent.origin.y))
    }

    private static func renderEraserMask(strokes: [EraserStroke], size: CGSize) -> CIImage? {
        guard size.width > 0, size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let shortSide = min(size.width, size.height)

        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            cg.setStrokeColor(UIColor.white.cgColor)
            cg.setFillColor(UIColor.white.cgColor)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            for stroke in strokes {
                guard let first = stroke.points.first else { continue }
                let radius = max(3, stroke.relativeRadius * shortSide)
                let diameter = radius * 2
                cg.setLineWidth(diameter)

                if stroke.points.count == 1 {
                    let pt = CGPoint(x: first.x * size.width, y: first.y * size.height)
                    cg.fillEllipse(in: CGRect(x: pt.x - radius, y: pt.y - radius, width: diameter, height: diameter))
                } else {
                    cg.beginPath()
                    cg.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
                    for pt in stroke.points.dropFirst() {
                        cg.addLine(to: CGPoint(x: pt.x * size.width, y: pt.y * size.height))
                    }
                    cg.strokePath()
                }
            }
        }

        return CIImage(image: image)
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        max(low, min(high, value))
    }
}
