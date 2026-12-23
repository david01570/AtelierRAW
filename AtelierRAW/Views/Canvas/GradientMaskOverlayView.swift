import SwiftUI

/// Interactive Lightroom-style handles for Linear & Radial gradient masks.
struct GradientMaskOverlayView: View {
    let imageSize: CGSize
    let kind: GradientMaskKind
    @Binding var linearMask: LinearGradientMaskState
    @Binding var radialMask: RadialGradientMaskState
    let onEditingBegan: () -> Void
    let onEditingEnded: () -> Void

    var body: some View {
        ZStack {
            if kind == .linear {
                linearHandles
            } else {
                radialHandles
            }
        }
        .frame(width: imageSize.width, height: imageSize.height)
    }

    private var linearHandles: some View {
        let p0 = CGPoint(x: linearMask.startPoint.x * imageSize.width, y: linearMask.startPoint.y * imageSize.height)
        let p1 = CGPoint(x: linearMask.endPoint.x * imageSize.width, y: linearMask.endPoint.y * imageSize.height)

        return ZStack {
            Path { path in
                path.move(to: p0)
                path.addLine(to: p1)
            }
            .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .allowsHitTesting(false)

            // Start anchor (100% effect)
            handlePin(label: "100%", color: Theme.aiPurple)
                .position(p0)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            onEditingBegan()
                            linearMask.isEnabled = true
                            linearMask.startPoint = clampNormalized(v.location)
                        }
                        .onEnded { _ in onEditingEnded() }
                )

            // End anchor (0% effect)
            handlePin(label: "0%", color: .white)
                .position(p1)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            onEditingBegan()
                            linearMask.isEnabled = true
                            linearMask.endPoint = clampNormalized(v.location)
                        }
                        .onEnded { _ in onEditingEnded() }
                )
        }
    }

    private var radialHandles: some View {
        let shortSide = min(imageSize.width, imageSize.height)
        let center = CGPoint(x: radialMask.center.x * imageSize.width, y: radialMask.center.y * imageSize.height)
        let radius = max(16, CGFloat(radialMask.radius) * shortSide)
        let edgePoint = CGPoint(x: min(imageSize.width - 8, center.x + radius), y: center.y)

        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                .frame(width: radius * 2, height: radius * 2)
                .position(center)
                .allowsHitTesting(false)

            // Center move pin
            Circle()
                .fill(Theme.aiPurple)
                .frame(width: 24, height: 24)
                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                .shadow(radius: 4)
                .position(center)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            onEditingBegan()
                            radialMask.isEnabled = true
                            radialMask.center = clampNormalized(v.location)
                        }
                        .onEnded { _ in onEditingEnded() }
                )

            // Edge radius resize handle
            Circle()
                .fill(Color.white)
                .frame(width: 20, height: 20)
                .overlay(Circle().stroke(Theme.aiPurple, lineWidth: 2))
                .shadow(radius: 3)
                .position(edgePoint)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            onEditingBegan()
                            radialMask.isEnabled = true
                            let dist = hypot(v.location.x - center.x, v.location.y - center.y)
                            radialMask.radius = max(0.08, min(0.9, Double(dist / max(1, shortSide))))
                        }
                        .onEnded { _ in onEditingEnded() }
                )
        }
    }

    private func handlePin(label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Circle()
                .fill(color)
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: 1.5))
                .shadow(radius: 4)
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.black.opacity(0.65)))
        }
    }

    private func clampNormalized(_ pt: CGPoint) -> CGPoint {
        guard imageSize.width > 1, imageSize.height > 1 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(
            x: max(0.02, min(0.98, pt.x / imageSize.width)),
            y: max(0.02, min(0.98, pt.y / imageSize.height))
        )
    }
}
