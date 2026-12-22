import CoreImage
import Foundation

struct HistogramData: Equatable {
    static let bins = 64
    let red: [Float]
    let green: [Float]
    let blue: [Float]
    let luminance: [Float]

    static let empty = HistogramData(
        red: Array(repeating: 0, count: bins),
        green: Array(repeating: 0, count: bins),
        blue: Array(repeating: 0, count: bins),
        luminance: Array(repeating: 0, count: bins)
    )
}

/// Fast GPU-accelerated RGB + Luminance histogram via CIAreaHistogram.
enum HistogramEngine {
    static func compute(from image: CIImage, context: CIContext) -> HistogramData {
        let extent = image.extent
        guard !extent.isEmpty, extent.width > 1, extent.height > 1 else {
            return .empty
        }

        // Downscale to ~192px wide before histogram for instant updates
        let maxSide = max(extent.width, extent.height)
        let workingImage: CIImage
        if maxSide > 192 {
            let scale = 192.0 / maxSide
            workingImage = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            workingImage = image
        }

        guard let filter = CIFilter(name: "CIAreaHistogram") else {
            return .empty
        }
        filter.setValue(workingImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: workingImage.extent), forKey: "inputExtent")
        filter.setValue(HistogramData.bins, forKey: "inputCount")
        filter.setValue(1.0, forKey: kCIInputScaleKey)

        guard let output = filter.outputImage else {
            return .empty
        }

        var rawPixels = [Float](repeating: 0, count: HistogramData.bins * 4)
        context.render(
            output,
            toBitmap: &rawPixels,
            rowBytes: HistogramData.bins * 4 * MemoryLayout<Float>.size,
            bounds: CGRect(x: 0, y: 0, width: HistogramData.bins, height: 1),
            format: .RGBAf,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        var r = [Float](repeating: 0, count: HistogramData.bins)
        var g = [Float](repeating: 0, count: HistogramData.bins)
        var b = [Float](repeating: 0, count: HistogramData.bins)
        var l = [Float](repeating: 0, count: HistogramData.bins)

        var maxVal: Float = 0.0001
        for i in 0..<HistogramData.bins {
            let rv = rawPixels[i * 4]
            let gv = rawPixels[i * 4 + 1]
            let bv = rawPixels[i * 4 + 2]
            let lv = 0.2126 * rv + 0.7152 * gv + 0.0722 * bv
            r[i] = rv
            g[i] = gv
            b[i] = bv
            l[i] = lv
            maxVal = max(maxVal, rv, gv, bv, lv)
        }

        // Normalize into 0...1 using mild gamma lift so shadows/highlights remain readable
        for i in 0..<HistogramData.bins {
            r[i] = min(1, pow(max(0, r[i] / maxVal), 0.72))
            g[i] = min(1, pow(max(0, g[i] / maxVal), 0.72))
            b[i] = min(1, pow(max(0, b[i] / maxVal), 0.72))
            l[i] = min(1, pow(max(0, l[i] / maxVal), 0.72))
        }

        return HistogramData(red: r, green: g, blue: b, luminance: l)
    }
}
