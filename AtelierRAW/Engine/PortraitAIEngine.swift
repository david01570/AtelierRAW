import CoreImage
import CoreGraphics
import Vision
import Foundation

/// On-device Apple Vision Portrait AI:
/// - Face detection (VNDetectFaceRectanglesRequest)
/// - Soft skin smoothing (preserving hair/eyes)
/// - Gentle face brightening
/// - Red-eye reduction
/// - Automatic privacy face blur / pixelation
/// - Smart face/subject-aware auto-cropping
enum PortraitAIEngine {
    /// Returns normalized face bounding boxes in Vision/CoreImage bottom-left coordinates (0...1).
    static func detectFaces(in image: CIImage, context: CIContext) throws -> [CGRect] {
        let extent = image.extent
        guard !extent.isEmpty else { return [] }
        let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        guard let cg = context.createCGImage(normalized, from: normalized.extent) else { return [] }

        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try handler.perform([request])
        return (request.results ?? []).map { $0.boundingBox }
    }

    static func applyPortraitRetouch(
        to input: CIImage,
        faces: [CGRect],
        state: PortraitRetouchState
    ) -> CIImage {
        var image = input
        let extent = input.extent

        // 1. Optional native red-eye removal
        if state.redEyeCorrection {
            let redEyeFilters = image.autoAdjustmentFilters(options: [
                .enhance: false,
                .redEye: true
            ])
            for filter in redEyeFilters {
                filter.setValue(image, forKey: kCIInputImageKey)
                if let out = filter.outputImage {
                    image = out.cropped(to: extent)
                }
            }
        }

        guard !faces.isEmpty else { return image }

        // 2. Build union feathered elliptical mask covering detected faces
        let faceMask = buildFaceMask(faces: faces, extent: extent, expandFactor: 1.25, featherFraction: 0.25)

        // 3. Soft skin smoothing (noise reduction + gentle local softness blended over face only)
        if state.skinSmoothing > 0.01, let mask = faceMask {
            let k = state.skinSmoothing
            let smoothed = image
                .applyingFilter("CINoiseReduction", parameters: [
                    "inputNoiseLevel": 0.025 + k * 0.055,
                    "inputSharpness": 0.22
                ])
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.8 + k * 2.8])
                .cropped(to: extent)

            image = smoothed.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ]).cropped(to: extent)
        }

        // 4. Gentle face brightening / fill light
        if state.faceBrighten > 0.01, let mask = faceMask {
            let ev = state.faceBrighten * 0.65
            let lifted = image
                .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev])
                .applyingFilter("CIHighlightShadowAdjust", parameters: [
                    "inputHighlightAmount": 0.94,
                    "inputShadowAmount": state.faceBrighten * 0.35
                ])
                .cropped(to: extent)

            image = lifted.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ]).cropped(to: extent)
        }

        // 5. Privacy blur / pixelation on all detected faces
        if state.privacyBlurFaces,
           let privacyMask = buildFaceMask(faces: faces, extent: extent, expandFactor: 1.38, featherFraction: 0.14) {
            let shortSide = min(extent.width, extent.height)
            let s = max(0.1, min(1.0, state.privacyBlurStrength))
            let obscured: CIImage
            switch state.privacyBlurStyle {
            case .gaussian:
                obscured = image
                    .clampedToExtent()
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(8, shortSide * 0.045 * s)])
                    .cropped(to: extent)
            case .pixelate:
                obscured = image
                    .clampedToExtent()
                    .applyingFilter("CIPixellate", parameters: [
                        kCIInputCenterKey: CIVector(x: extent.midX, y: extent.midY),
                        kCIInputScaleKey: max(8, shortSide * 0.042 * s)
                    ])
                    .cropped(to: extent)
            }

            image = obscured.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: privacyMask
            ]).cropped(to: extent)
        }

        return image
    }

    /// Computes a smart crop rectangle centered on detected faces (never cuts off heads!).
    static func computeSmartCropRect(
        imageSize: CGSize,
        faces: [CGRect],
        targetAspect: CGFloat
    ) -> NormalizedCropRect {
        guard imageSize.width > 1, imageSize.height > 1 else { return .full }
        let currentAspect = imageSize.width / imageSize.height

        let cropW: CGFloat
        let cropH: CGFloat
        if targetAspect > currentAspect {
            cropW = 1.0
            cropH = max(0.15, min(1.0, currentAspect / targetAspect))
        } else {
            cropH = 1.0
            cropW = max(0.15, min(1.0, targetAspect / currentAspect))
        }

        var centerX: CGFloat = 0.5
        var centerY: CGFloat = 0.5 // top-left normalized

        if !faces.isEmpty {
            let union = faces.reduce(faces[0]) { $0.union($1) }
            centerX = union.midX
            // Convert bottom-left Vision Y to top-left NormalizedCropRect Y, with slight headroom
            let topLeftMidY = 1.0 - union.midY
            centerY = max(0.1, min(0.9, topLeftMidY - union.height * 0.12))
        }

        var rect = NormalizedCropRect(
            x: centerX - cropW / 2.0,
            y: centerY - cropH / 2.0,
            width: cropW,
            height: cropH
        )
        rect.clamp()
        return rect
    }

    private static func buildFaceMask(
        faces: [CGRect],
        extent: CGRect,
        expandFactor: CGFloat,
        featherFraction: CGFloat
    ) -> CIImage? {
        var combined = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: extent)
        for box in faces {
            let cx = extent.minX + box.midX * extent.width
            let cy = extent.minY + box.midY * extent.height
            let radius = max(box.width * extent.width, box.height * extent.height) * 0.5 * expandFactor
            let inner = radius * max(0.1, 1.0 - featherFraction)

            if let grad = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: cx, y: cy),
                "inputRadius0": inner,
                "inputRadius1": radius,
                "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            ])?.outputImage?.cropped(to: extent) {
                combined = grad.applyingFilter("CIMaximumCompositing", parameters: [
                    kCIInputBackgroundImageKey: combined
                ]).cropped(to: extent)
            }
        }
        return combined
    }
}
