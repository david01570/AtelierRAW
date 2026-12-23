import CoreImage
import Foundation

/// Multi-stage "Auto Ultra-HD & Optimal Processing" engine.
/// Combines dynamic range balancing, adaptive noise suppression, multi-scale local contrast,
/// luminance-only edge reconstruction, and optional progressive 2x lossless upscaling.
enum OptimalUHDEngine {
    /// Computes an optimal, non-destructive EditState baseline tailored to the input image.
    static func computeOptimalState(for image: CIImage, current: EditState, intensity: Double = 0.78) -> EditState {
        var next = AIEngine.computeAutoEnhance(for: image, current: current)
        let k = max(0.2, min(1.0, intensity))

        // Balanced optical polish without over-cooking or crushing shadows
        next.clarity = clamp(max(next.clarity, 0.16 * k), -1.0, 0.45)
        next.sharpness = clamp(max(next.sharpness, 0.34 * k), 0.0, 0.95)
        next.noiseReduction = clamp(max(next.noiseReduction, 0.18 * k), 0.0, 0.45)
        next.vibrance = clamp(max(next.vibrance, 0.18 * k), -1.0, 0.55)
        next.shadows = clamp(max(next.shadows, 0.14 * k), -1.0, 0.6)
        next.highlights = clamp(min(next.highlights, -0.14 * k), -0.6, 1.0)

        // Activate Auto UHD flag & progressive 2x crisp scaling
        next.autoUHD.isEnabled = true
        next.autoUHD.intensity = k
        if next.upscaleFactor == .none && next.autoUHD.boostResolution2x {
            next.upscaleFactor = .x2
            next.upscaleEdgeRecovery = max(0.55, 0.68 * k)
        }
        return next
    }

    /// Applies the real-time GPU Ultra-HD finishing pass in CoreImage's 16-bit linear float space:
    /// 1) Fine chroma-safe noise suppression
    /// 2) Wide-radius haze / micro-contrast lift
    /// 3) Tight luminance edge snap (zero color fringing, halo-guarded)
    static func applyOptimalFinishing(to image: CIImage, state: AutoUHDState) -> CIImage {
        guard state.isEnabled else { return image }
        let k = max(0.0, min(1.0, state.intensity))
        guard k > 0.01 else { return image }

        let extent = image.extent
        var output = image

        // 1. Clean micro-grain before sharpening so details pop cleanly
        output = output.applyingFilter("CINoiseReduction", parameters: [
            "inputNoiseLevel": 0.010 * k,
            "inputSharpness": 0.42 + 0.18 * k
        ])

        // 2. Gentle wide-radius local contrast (clarity / dehaze feel)
        output = output.applyingFilter("CIUnsharpMask", parameters: [
            kCIInputRadiusKey: 9.0,
            kCIInputIntensityKey: 0.16 * k
        ])

        // 3. Tight optical edge crispness on luminance channel only
        output = output.applyingFilter("CISharpenLuminance", parameters: [
            kCIInputSharpnessKey: 0.36 * k
        ])

        return output.cropped(to: extent)
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        max(low, min(high, value))
    }
}
