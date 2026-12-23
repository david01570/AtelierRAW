import Foundation
import CoreImage

/// Builds a single fused 32^3 GPU 3D Color Cube combining:
/// 1) 8-band HSL Color Mixer
/// 2) 3-way Split Toning Color Grading (Shadows / Midtones / Highlights)
/// 3) Master + R / G / B smooth Tone Curves
enum ColorCubeEngine {
    static let cubeSize = 32

    static func apply(
        to image: CIImage,
        curves: ToneCurvesState,
        hsl: HSLColorMixer,
        grading: ColorGradingState,
        dimension: Int = cubeSize
    ) -> CIImage {
        let needsCurves = !curves.isNeutral
        let needsHSL = !hsl.isNeutral
        let needsGrading = !grading.isNeutral
        guard needsCurves || needsHSL || needsGrading else { return image }

        let dim = max(11, min(32, dimension))
        let cubeData = generateCubeData(
            dimension: dim,
            curves: curves,
            hsl: hsl,
            grading: grading,
            applyCurves: needsCurves,
            applyHSL: needsHSL,
            applyGrading: needsGrading
        )

        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return image }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(dim, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(colorSpace, forKey: "inputColorSpace")

        return filter.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func generateCubeData(
        dimension n: Int,
        curves: ToneCurvesState,
        hsl: HSLColorMixer,
        grading: ColorGradingState,
        applyCurves: Bool,
        applyHSL: Bool,
        applyGrading: Bool
    ) -> Data {
        let denom = Double(n - 1)
        var table = [Float](repeating: 1.0, count: n * n * n * 4)

        let bands = hsl.allBands
        let shadowRGB = grading.shadows.rgbTint()
        let midRGB = grading.midtones.rgbTint()
        let highRGB = grading.highlights.rgbTint()
        let balShift = grading.balance * 0.22

        // Precompute 256-sample LUTs for fast curve lookup inside cube loop
        let masterLUT = (0...255).map { curves.master.evaluate(Double($0) / 255.0) }
        let redLUT = (0...255).map { curves.red.evaluate(Double($0) / 255.0) }
        let greenLUT = (0...255).map { curves.green.evaluate(Double($0) / 255.0) }
        let blueLUT = (0...255).map { curves.blue.evaluate(Double($0) / 255.0) }

        var offset = 0
        for bIndex in 0..<n {
            let b0 = Double(bIndex) / denom
            for gIndex in 0..<n {
                let g0 = Double(gIndex) / denom
                for rIndex in 0..<n {
                    let r0 = Double(rIndex) / denom

                    var r = r0
                    var g = g0
                    var b = b0

                    // 1. 8-band HSL mixer
                    if applyHSL {
                        var (h, s, l) = rgbToHSL(r: r, g: g, b: b)
                        if s > 0.015 {
                            let hDeg = h * 360.0
                            var deltaH = 0.0
                            var deltaS = 0.0
                            var deltaL = 0.0
                            for (band, adj) in bands where !adj.isNeutral {
                                let dist = circularDistance(hDeg, band.centerHueDegrees)
                                let weight = max(0.0, 1.0 - dist / 42.0)
                                let smooth = weight * weight * (3.0 - 2.0 * weight)
                                if smooth > 0.0001 {
                                    deltaH += adj.hue * (36.0 / 360.0) * smooth
                                    deltaS += adj.saturation * smooth
                                    deltaL += adj.luminance * 0.35 * smooth
                                }
                            }
                            if deltaH != 0 || deltaS != 0 || deltaL != 0 {
                                let satMask = min(1.0, s * 2.4)
                                h = (h + deltaH).truncatingRemainder(dividingBy: 1.0)
                                if h < 0 { h += 1.0 }
                                s = max(0.0, min(1.0, s * (1.0 + deltaS * 0.85)))
                                l = max(0.0, min(1.0, l + deltaL * satMask))
                                (r, g, b) = hslToRGB(h: h, s: s, l: l)
                            }
                        }
                    }

                    // 2. 3-way Color Grading (Shadows / Midtones / Highlights)
                    if applyGrading {
                        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        let shifted = max(0.0, min(1.0, luma + balShift))
                        let wShadow = max(0.0, min(1.0, (0.55 - shifted) / 0.55))
                        let wHigh = max(0.0, min(1.0, (shifted - 0.45) / 0.55))
                        let wMid = max(0.0, 1.0 - abs(shifted - 0.5) * 2.0)
                        let strength = 0.38

                        r = max(0.0, min(1.0, r + (shadowRGB.0 * wShadow + midRGB.0 * wMid + highRGB.0 * wHigh) * strength))
                        g = max(0.0, min(1.0, g + (shadowRGB.1 * wShadow + midRGB.1 * wMid + highRGB.1 * wHigh) * strength))
                        b = max(0.0, min(1.0, b + (shadowRGB.2 * wShadow + midRGB.2 * wMid + highRGB.2 * wHigh) * strength))
                    }

                    // 3. RGB + Master Tone Curves
                    if applyCurves {
                        r = sample(masterLUT, r)
                        g = sample(masterLUT, g)
                        b = sample(masterLUT, b)
                        r = sample(redLUT, r)
                        g = sample(greenLUT, g)
                        b = sample(blueLUT, b)
                    }

                    table[offset + 0] = Float(r)
                    table[offset + 1] = Float(g)
                    table[offset + 2] = Float(b)
                    table[offset + 3] = 1.0
                    offset += 4
                }
            }
        }

        return table.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func sample(_ lut: [Double], _ value: Double) -> Double {
        let clamped = max(0.0, min(1.0, value)) * 255.0
        let i0 = Int(floor(clamped))
        let i1 = min(255, i0 + 1)
        let f = clamped - Double(i0)
        return lut[i0] * (1.0 - f) + lut[i1] * f
    }

    private static func circularDistance(_ a: Double, _ b: Double) -> Double {
        let diff = abs(a - b).truncatingRemainder(dividingBy: 360.0)
        return min(diff, 360.0 - diff)
    }

    private static func rgbToHSL(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC
        let l = (maxC + minC) * 0.5
        if delta < 0.00001 {
            return (0, 0, l)
        }
        let s = delta / (1.0 - abs(2.0 * l - 1.0) + 0.00001)
        var h: Double
        if maxC == r {
            h = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
        } else if maxC == g {
            h = ((b - r) / delta) + 2.0
        } else {
            h = ((r - g) / delta) + 4.0
        }
        h /= 6.0
        if h < 0 { h += 1.0 }
        return (h, max(0, min(1, s)), max(0, min(1, l)))
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        let c = (1.0 - abs(2.0 * l - 1.0)) * s
        let h6 = h * 6.0
        let x = c * (1.0 - abs(h6.truncatingRemainder(dividingBy: 2.0) - 1.0))
        let m = l - c * 0.5

        let r1: Double
        let g1: Double
        let b1: Double
        switch Int(floor(h6)) % 6 {
        case 0: (r1, g1, b1) = (c, x, 0)
        case 1: (r1, g1, b1) = (x, c, 0)
        case 2: (r1, g1, b1) = (0, c, x)
        case 3: (r1, g1, b1) = (0, x, c)
        case 4: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        return (max(0, min(1, r1 + m)), max(0, min(1, g1 + m)), max(0, min(1, b1 + m)))
    }
}
