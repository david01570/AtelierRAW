import CoreImage
import Foundation

/// Multi-stage progressive lossless upscaling engine operating in CoreImage's 16-bit floating-point pipeline.
/// Uses progressive 2x Lanczos resampling + micro-noise cleaning + luminance edge recovery to avoid halos and ringing.
enum UpscalerEngine {
    /// Maximum output long edge guard to keep memory safe on mobile GPUs while allowing up to ~48-64 MP.
    static let maxSafeOutputDimension: CGFloat = 8192

    static func upscale(
        _ image: CIImage,
        factor: UpscaleFactor,
        edgeRecovery: Double,
        isPreview: Bool
    ) -> CIImage {
        guard factor != .none else { return image }

        let currentExtent = image.extent
        guard currentExtent.width > 1, currentExtent.height > 1 else { return image }

        // In live interactive preview, show crisp detail recovery without blowing up GPU memory.
        let targetFactor: CGFloat = isPreview ? min(CGFloat(factor.rawValue), 1.5) : CGFloat(factor.rawValue)
        let currentMax = max(currentExtent.width, currentExtent.height)
        let clampedFactor = isPreview
            ? targetFactor
            : min(targetFactor, max(1.0, maxSafeOutputDimension / currentMax))

        guard clampedFactor > 1.001 else { return image }

        var output = image
        var remaining = clampedFactor
        let clampedEdge = max(0.0, min(1.0, edgeRecovery))

        // Progressive 2x stages produce noticeably sharper edges and fewer Lanczos ringing artifacts than one huge jump.
        while remaining > 1.01 {
            let stepScale = min(2.0, remaining)
            output = output.applyingFilter("CILanczosScaleTransform", parameters: [
                kCIInputScaleKey: stepScale,
                kCIInputAspectRatioKey: 1.0
            ])

            if clampedEdge > 0.01 {
                // Light denoise before edge recovery so sensor grain is not amplified.
                output = output.applyingFilter("CINoiseReduction", parameters: [
                    "inputNoiseLevel": 0.008 + clampedEdge * 0.008,
                    "inputSharpness": 0.35 + clampedEdge * 0.25
                ])

                // Fine luminance sharpening keeps micro-texture crisp without color fringing.
                output = output.applyingFilter("CISharpenLuminance", parameters: [
                    kCIInputSharpnessKey: 0.28 + clampedEdge * 0.55
                ])

                // Gentle unsharp pass for edge snap.
                output = output.applyingFilter("CIUnsharpMask", parameters: [
                    kCIInputRadiusKey: 1.2,
                    kCIInputIntensityKey: 0.12 + clampedEdge * 0.22
                ])
            }

            remaining /= stepScale
        }

        // Clamp strictly to valid integral pixel bounds.
        let targetRect = CGRect(
            x: 0,
            y: 0,
            width: round(currentExtent.width * clampedFactor),
            height: round(currentExtent.height * clampedFactor)
        )
        return output
            .transformed(by: CGAffineTransform(translationX: -output.extent.origin.x, y: -output.extent.origin.y))
            .cropped(to: targetRect)
    }

    static func projectedSize(for size: CGSize, factor: UpscaleFactor) -> CGSize {
        guard factor != .none else { return size }
        let rawMax = max(size.width, size.height)
        guard rawMax > 0 else { return size }
        let allowed = min(CGFloat(factor.rawValue), max(1.0, maxSafeOutputDimension / rawMax))
        return CGSize(width: round(size.width * allowed), height: round(size.height * allowed))
    }
}
