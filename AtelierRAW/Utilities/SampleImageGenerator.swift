import UIKit
import CoreGraphics

/// Generates a rich high-resolution synthetic sample photo so users can immediately test
/// color grading, RAW-like tones, cropping, AI subject cutout, magic eraser, and upscaling.
enum SampleImageGenerator {
    static func makeDemoImage(size: CGSize = CGSize(width: 1600, height: 1200)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            let w = size.width
            let h = size.height
            let space = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

            // Twilight alpine sky gradient
            let skyColors = [
                UIColor(red: 0.08, green: 0.14, blue: 0.28, alpha: 1).cgColor,
                UIColor(red: 0.24, green: 0.34, blue: 0.56, alpha: 1).cgColor,
                UIColor(red: 0.88, green: 0.49, blue: 0.32, alpha: 1).cgColor,
                UIColor(red: 0.99, green: 0.80, blue: 0.52, alpha: 1).cgColor
            ] as CFArray
            if let skyGrad = CGGradient(colorsSpace: space, colors: skyColors, locations: [0.0, 0.38, 0.72, 1.0]) {
                cg.drawLinearGradient(skyGrad, start: .zero, end: CGPoint(x: 0, y: h * 0.65), options: [])
            }

            // Glowing low sun
            let sunCenter = CGPoint(x: w * 0.62, y: h * 0.46)
            let sunColors = [
                UIColor(red: 1.0, green: 0.97, blue: 0.86, alpha: 1.0).cgColor,
                UIColor(red: 1.0, green: 0.78, blue: 0.38, alpha: 0.65).cgColor,
                UIColor(red: 1.0, green: 0.45, blue: 0.25, alpha: 0.0).cgColor
            ] as CFArray
            if let sunGrad = CGGradient(colorsSpace: space, colors: sunColors, locations: [0.0, 0.28, 1.0]) {
                cg.drawRadialGradient(
                    sunGrad,
                    startCenter: sunCenter, startRadius: 8,
                    endCenter: sunCenter, endRadius: w * 0.24,
                    options: [.drawsAfterEndLocation]
                )
            }

            // Distant mountain range
            drawRidge(
                in: cg, size: size,
                points: [(0, 0.62), (0.14, 0.49), (0.28, 0.56), (0.45, 0.42), (0.62, 0.53), (0.80, 0.39), (1.0, 0.54)],
                color: UIColor(red: 0.28, green: 0.24, blue: 0.36, alpha: 1)
            )

            // Mid mountain range with warm rim light
            drawRidge(
                in: cg, size: size,
                points: [(0, 0.68), (0.18, 0.55), (0.34, 0.61), (0.52, 0.48), (0.71, 0.59), (0.88, 0.50), (1.0, 0.62)],
                color: UIColor(red: 0.16, green: 0.17, blue: 0.25, alpha: 1)
            )

            // Lake reflection area
            let lakeRect = CGRect(x: 0, y: h * 0.63, width: w, height: h * 0.37)
            let lakeColors = [
                UIColor(red: 0.68, green: 0.45, blue: 0.38, alpha: 1).cgColor,
                UIColor(red: 0.16, green: 0.22, blue: 0.34, alpha: 1).cgColor,
                UIColor(red: 0.06, green: 0.09, blue: 0.15, alpha: 1).cgColor
            ] as CFArray
            if let lakeGrad = CGGradient(colorsSpace: space, colors: lakeColors, locations: [0.0, 0.45, 1.0]) {
                cg.saveGState()
                cg.clip(to: lakeRect)
                cg.drawLinearGradient(lakeGrad, start: CGPoint(x: 0, y: lakeRect.minY), end: CGPoint(x: 0, y: lakeRect.maxY), options: [])
                // Sun shimmer on water
                cg.setFillColor(UIColor(red: 1.0, green: 0.85, blue: 0.55, alpha: 0.28).cgColor)
                for i in 0..<24 {
                    let y = lakeRect.minY + CGFloat(i) * (lakeRect.height / 24.0)
                    let width = max(22, 240 - CGFloat(i) * 7)
                    let jitter = CGFloat((i * 37) % 31) - 15
                    let bar = CGRect(x: sunCenter.x - width / 2 + jitter, y: y, width: width, height: 4)
                    cg.fill(bar)
                }
                cg.restoreGState()
            }

            // Foreground silhouette ridge on left
            drawRidge(
                in: cg, size: size,
                points: [(0, 0.72), (0.12, 0.68), (0.26, 0.78), (0.42, 0.86), (0.60, 0.94), (0.82, 0.90), (1.0, 0.84)],
                color: UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1)
            )

            // Crisp lighthouse/monolith subject on foreground point for testing AI tools & eraser
            cg.setFillColor(UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1).cgColor)
            let poleX = w * 0.22
            let poleY = h * 0.69
            cg.fill(CGRect(x: poleX - 18, y: poleY - 120, width: 36, height: 130))
            let roof = UIBezierPath()
            roof.move(to: CGPoint(x: poleX - 24, y: poleY - 120))
            roof.addLine(to: CGPoint(x: poleX, y: poleY - 156))
            roof.addLine(to: CGPoint(x: poleX + 24, y: poleY - 120))
            roof.close()
            roof.fill()
            cg.setFillColor(UIColor(red: 1.0, green: 0.90, blue: 0.56, alpha: 1).cgColor)
            cg.fillEllipse(in: CGRect(x: poleX - 8, y: poleY - 110, width: 16, height: 16))
        }
    }

    private static func drawRidge(in cg: CGContext, size: CGSize, points: [(CGFloat, CGFloat)], color: UIColor) {
        let path = UIBezierPath()
        guard let first = points.first else { return }
        path.move(to: CGPoint(x: first.0 * size.width, y: first.1 * size.height))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.0 * size.width, y: point.1 * size.height))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: size.height))
        path.close()
        cg.setFillColor(color.cgColor)
        path.fill()
    }
}
