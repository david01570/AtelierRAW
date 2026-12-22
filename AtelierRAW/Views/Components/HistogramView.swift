import SwiftUI

/// Real-time translucent RGB + Luminance histogram overlay.
struct HistogramView: View {
    let data: HistogramData

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.60))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                )

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                // Quarter grid lines
                Path { path in
                    for i in 1..<4 {
                        let x = w * CGFloat(i) / 4.0
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: h))
                    }
                }
                .stroke(Color.white.opacity(0.10), lineWidth: 0.5)

                // Red, Green, Blue additive waveform layers
                histogramPath(values: data.red, in: geo.size)
                    .fill(Color.red.opacity(0.42))
                    .blendMode(.screen)

                histogramPath(values: data.green, in: geo.size)
                    .fill(Color.green.opacity(0.42))
                    .blendMode(.screen)

                histogramPath(values: data.blue, in: geo.size)
                    .fill(Color.blue.opacity(0.45))
                    .blendMode(.screen)

                // Luminance outline
                histogramStrokePath(values: data.luminance, in: geo.size)
                    .stroke(Color.white.opacity(0.75), lineWidth: 1)
            }
            .padding(6)
        }
        .frame(width: 148, height: 64)
        .allowsHitTesting(false)
    }

    private func histogramPath(values: [Float], in size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        path.move(to: CGPoint(x: 0, y: size.height))
        let stepX = size.width / CGFloat(values.count - 1)
        for (idx, v) in values.enumerated() {
            let x = CGFloat(idx) * stepX
            let y = size.height * (1.0 - CGFloat(max(0, min(1, v))))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    private func histogramStrokePath(values: [Float], in size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let stepX = size.width / CGFloat(values.count - 1)
        for (idx, v) in values.enumerated() {
            let x = CGFloat(idx) * stepX
            let y = size.height * (1.0 - CGFloat(max(0, min(1, v))))
            if idx == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
