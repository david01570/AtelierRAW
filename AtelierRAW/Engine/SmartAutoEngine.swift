import CoreImage
import CoreGraphics
import Foundation
import Vision

/// Intelligent single-tap "Auto Parfait" engine that analyzes real image statistics:
/// - Luminance percentiles (p2, p10, p50, p90, p98)
/// - Dynamic range & haze detection
/// - Grey-world RGB color cast (auto white balance)
/// - Average saturation
/// - Optional Vision face detection exposure bias
/// Produces a transparent, non-destructive, editable EditState + human-readable report.
enum SmartAutoEngine {
    static func analyzeAndOptimize(
        image: CIImage,
        current: EditState,
        context: CIContext
    ) -> (EditState, SmartAutoReport) {
        let extent = image.extent
        guard extent.width > 4, extent.height > 4 else {
            return (current, SmartAutoReport(summaryLine: "Image trop petite", details: []))
        }

        let normalized = image.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        let maxSide = max(normalized.extent.width, normalized.extent.height)
        let sampleSize = 160.0
        let scale = min(1.0, sampleSize / maxSide)
        let scaled = normalized.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let w = max(1, Int(round(scaled.extent.width)))
        let h = max(1, Int(round(scaled.extent.height)))
        let bytesPerRow = w * 4
        var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)

        context.render(
            scaled,
            toBitmap: &pixels,
            rowBytes: bytesPerRow,
            bounds: CGRect(x: 0, y: 0, width: w, height: h),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        let total = w * h
        var lumHist = [Int](repeating: 0, count: 256)
        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var sumSat = 0.0
        var midtoneCount = 0

        for i in 0..<total {
            let idx = i * 4
            let r = Double(pixels[idx]) / 255.0
            let g = Double(pixels[idx + 1]) / 255.0
            let b = Double(pixels[idx + 2]) / 255.0
            let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let bin = max(0, min(255, Int(round(luma * 255.0))))
            lumHist[bin] += 1

            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0.01 ? (maxC - minC) / maxC : 0.0
            sumSat += sat

            // Only sample non-clipped midtones for grey-world white balance
            if luma > 0.14 && luma < 0.86 {
                sumR += r
                sumG += g
                sumB += b
                midtoneCount += 1
            }
        }

        let p2 = percentile(lumHist, total: total, fraction: 0.02)
        let p10 = percentile(lumHist, total: total, fraction: 0.10)
        let p50 = percentile(lumHist, total: total, fraction: 0.50)
        let p90 = percentile(lumHist, total: total, fraction: 0.90)
        let p98 = percentile(lumHist, total: total, fraction: 0.98)
        let avgSat = sumSat / Double(max(1, total))
        let dynamicSpread = p98 - p2

        // Check faces via Vision for flattering portrait exposure
        let faces = (try? PortraitAIEngine.detectFaces(in: scaled, context: context)) ?? []

        var next = current
        var notes: [String] = []

        // 1. Exposure: guide median luminance smoothly toward photographic ~0.46
        var evDelta = (0.46 - p50) * 1.95
        if p98 > 0.95 && evDelta > 0 {
            evDelta *= 0.45 // Protect bright skies / highlights
        }
        if !faces.isEmpty {
            evDelta += 0.08 // Slightly brighter, cleaner skin tones
        }
        evDelta = clamp(evDelta, -1.1, 1.15)
        if abs(evDelta) > 0.04 {
            next.exposure = round2(evDelta)
            notes.append(String(format: "EV %+.2f", next.exposure))
        }

        // 2. Highlights & Shadows recovery based on tails
        if p90 > 0.78 || p98 > 0.94 {
            next.highlights = round2(clamp(-(p90 - 0.70) * 1.8, -0.65, -0.08))
            notes.append(String(format: "HL %+.0f", next.highlights * 100))
        }
        if p10 < 0.18 || p50 < 0.40 {
            next.shadows = round2(clamp((0.24 - p10) * 2.2, 0.10, 0.65))
            notes.append(String(format: "Ombres %+.0f", next.shadows * 100))
        }

        // 3. Blacks / Whites anchoring
        if p2 > 0.09 {
            next.blacks = round2(clamp(-(p2 - 0.05) * 1.5, -0.45, -0.05))
        }
        if p98 < 0.88 {
            next.whites = round2(clamp((0.94 - p98) * 1.4, 0.08, 0.45))
        }

        // 4. Dehaze & Contrast for flat / misty images
        if dynamicSpread < 0.78 {
            next.dehaze = round2(clamp((0.84 - dynamicSpread) * 0.95, 0.08, 0.42))
            next.contrast = round2(clamp((0.82 - dynamicSpread) * 0.65, 0.08, 0.34))
            notes.append(String(format: "Dehaze %+.0f", next.dehaze * 100))
        } else {
            next.contrast = round2(clamp(max(next.contrast, 0.10), -0.3, 0.35))
        }

        // 5. Gentle grey-world White Balance (Température & Teinte)
        if midtoneCount > total / 6 {
            let avgR = sumR / Double(midtoneCount)
            let avgG = sumG / Double(midtoneCount)
            let avgB = sumB / Double(midtoneCount)
            let neutral = (avgR + avgG + avgB) / 3.0
            if neutral > 0.05 {
                let rbBias = (avgB - avgR) / neutral
                let gBias = (avgG - (avgR + avgB) * 0.5) / neutral
                // Positive temperature warms up blue-biased photos
                let temp = clamp(rbBias * 52.0, -28.0, 28.0)
                let tint = clamp(gBias * 42.0, -20.0, 20.0)
                if abs(temp) > 2.5 {
                    next.temperature = round(temp)
                    notes.append(String(format: "WB %+.0f", next.temperature))
                }
                if abs(tint) > 2.5 {
                    next.tint = round(tint)
                }
            }
        }

        // 6. Perceptual Vibrance (lift muted images without frying vivid hues)
        let vibranceTarget = clamp((0.46 - avgSat) * 0.85, 0.06, 0.38)
        next.vibrance = round2(vibranceTarget)
        notes.append(String(format: "Vibrance %+.0f", next.vibrance * 100))

        // 7. Gentle optical crispness
        next.clarity = round2(max(next.clarity, 0.14))
        next.sharpness = round2(max(next.sharpness, 0.24))

        // 8. Portrait-aware touch if faces detected
        if !faces.isEmpty {
            next.portrait.faceBrighten = max(next.portrait.faceBrighten, 0.26)
            next.portrait.skinSmoothing = max(next.portrait.skinSmoothing, 0.20)
            notes.append("\(faces.count) visage(s)")
        }

        let summary = notes.isEmpty ? "Exposition & couleurs déjà équilibrées" : notes.joined(separator: " · ")
        return (next, SmartAutoReport(summaryLine: summary, details: notes))
    }

    private static func percentile(_ hist: [Int], total: Int, fraction: Double) -> Double {
        let target = Double(total) * fraction
        var cumulative = 0.0
        for (i, count) in hist.enumerated() {
            cumulative += Double(count)
            if cumulative >= target {
                return Double(i) / 255.0
            }
        }
        return 1.0
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        max(lo, min(hi, v))
    }

    private static func round2(_ v: Double) -> Double {
        (v * 100.0).rounded() / 100.0
    }
}
