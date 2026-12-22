import SwiftUI
import UIKit

/// Interactive 5-point smooth spline Tone Curve editor with background luminance histogram.
struct ToneCurveEditorView: View {
    @Binding var curves: ToneCurvesState
    @Binding var selectedChannel: ToneCurveChannel
    let histogram: HistogramData
    var onEditingBegan: (() -> Void)? = nil
    var onEditingEnded: (() -> Void)? = nil

    @State private var activePointIndex: Int?

    var body: some View {
        VStack(spacing: 8) {
            // Channel picker + reset
            HStack(spacing: 6) {
                ForEach(ToneCurveChannel.allCases) { ch in
                    let isSelected = selectedChannel == ch
                    let isEdited = !curves.curve(for: ch).isLinear
                    Button {
                        selectedChannel = ch
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(ch.color)
                                .frame(width: 7, height: 7)
                            Text(ch.title)
                                .font(.system(size: 11, weight: .bold))
                            if isEdited {
                                Circle()
                                    .fill(Color.white.opacity(0.8))
                                    .frame(width: 3, height: 3)
                            }
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? Theme.surfaceElevated : Theme.surface)
                        )
                    }
                }

                Spacer()

                if !curves.curve(for: selectedChannel).isLinear {
                    Button {
                        onEditingBegan?()
                        withAnimation(.easeOut(duration: 0.16)) {
                            curves.setCurve(.linear, for: selectedChannel)
                        }
                        onEditingEnded?()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .padding(6)
                            .background(Circle().fill(Theme.surface))
                    }
                }
            }

            // Interactive curve canvas
            GeometryReader { geo in
                let size = geo.size
                let activeCurve = curves.curve(for: selectedChannel)
                let xs: [Double] = [0.0, 0.25, 0.5, 0.75, 1.0]
                let ys = activeCurve.values

                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.55))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.7)
                        )

                    // Grid + identity diagonal
                    Canvas { ctx, sz in
                        for i in 1..<4 {
                            let gx = sz.width * CGFloat(i) / 4.0
                            let gy = sz.height * CGFloat(i) / 4.0
                            var vp = Path()
                            vp.move(to: CGPoint(x: gx, y: 0))
                            vp.addLine(to: CGPoint(x: gx, y: sz.height))
                            ctx.stroke(vp, with: .color(.white.opacity(0.08)), lineWidth: 0.6)

                            var hp = Path()
                            hp.move(to: CGPoint(x: 0, y: gy))
                            hp.addLine(to: CGPoint(x: sz.width, y: gy))
                            ctx.stroke(hp, with: .color(.white.opacity(0.08)), lineWidth: 0.6)
                        }

                        var diag = Path()
                        diag.move(to: CGPoint(x: 0, y: sz.height))
                        diag.addLine(to: CGPoint(x: sz.width, y: 0))
                        ctx.stroke(diag, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        // Subtle background luminance histogram
                        if histogram.luminance.count > 1 {
                            var hPath = Path()
                            hPath.move(to: CGPoint(x: 0, y: sz.height))
                            let step = sz.width / CGFloat(histogram.luminance.count - 1)
                            for (i, v) in histogram.luminance.enumerated() {
                                let px = CGFloat(i) * step
                                let py = sz.height * (1.0 - CGFloat(v) * 0.78)
                                hPath.addLine(to: CGPoint(x: px, y: py))
                            }
                            hPath.addLine(to: CGPoint(x: sz.width, y: sz.height))
                            hPath.closeSubpath()
                            ctx.fill(hPath, with: .color(.white.opacity(0.09)))
                        }

                        // Draw inactive RGB curves faintly for reference
                        for ch in ToneCurveChannel.allCases where ch != selectedChannel && !curves.curve(for: ch).isLinear {
                            drawCurve(curves.curve(for: ch), in: sz, ctx: &ctx, color: ch.color.opacity(0.35), width: 1.2)
                        }

                        // Draw active smooth spline curve
                        drawCurve(activeCurve, in: sz, ctx: &ctx, color: selectedChannel.color, width: 2.4)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    // Control point handles
                    ForEach(0..<5, id: \.self) { idx in
                        let px = CGFloat(xs[idx]) * size.width
                        let py = CGFloat(1.0 - ys[idx]) * size.height
                        let isActive = activePointIndex == idx
                        Circle()
                            .fill(isActive ? selectedChannel.color : Color.white)
                            .frame(width: isActive ? 16 : 12, height: isActive ? 16 : 12)
                            .overlay(Circle().stroke(Color.black.opacity(0.7), lineWidth: 1.5))
                            .shadow(color: selectedChannel.color.opacity(isActive ? 0.65 : 0.25), radius: 5)
                            .position(x: px, y: py)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard size.width > 1, size.height > 1 else { return }
                            if activePointIndex == nil {
                                onEditingBegan?()
                                let normX = Double(max(0, min(1, value.location.x / size.width)))
                                let nearest = (0..<5).min { abs(xs[$0] - normX) < abs(xs[$1] - normX) } ?? 2
                                activePointIndex = nearest
                            }
                            guard let idx = activePointIndex else { return }
                            var updated = curves.curve(for: selectedChannel)
                            var arr = updated.values
                            let normY = Double(max(0, min(1, 1.0 - value.location.y / size.height)))
                            arr[idx] = normY
                            updated.values = arr
                            curves.setCurve(updated, for: selectedChannel)
                        }
                        .onEnded { _ in
                            activePointIndex = nil
                            onEditingEnded?()
                        }
                )
            }
            .frame(height: 122)
        }
    }

    private func drawCurve(_ curve: ToneCurvePoints, in size: CGSize, ctx: inout GraphicsContext, color: Color, width: CGFloat) {
        var path = Path()
        let samples = 48
        for i in 0...samples {
            let x = Double(i) / Double(samples)
            let y = curve.evaluate(x)
            let pt = CGPoint(x: CGFloat(x) * size.width, y: CGFloat(1.0 - y) * size.height)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        ctx.stroke(path, with: .color(color), lineWidth: width)
    }
}
