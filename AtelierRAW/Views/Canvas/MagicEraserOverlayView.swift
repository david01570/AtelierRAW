import SwiftUI

/// Interactive brush overlay where users paint over objects to remove with the Magic Eraser.
struct MagicEraserOverlayView: View {
    let imageSize: CGSize
    let brushRelativeRadius: CGFloat
    let onCommitStroke: (EraserStroke) -> Void

    @State private var activePoints: [CGPoint] = []
    @State private var cursorPoint: CGPoint?

    var body: some View {
        let shortSide = min(imageSize.width, imageSize.height)
        let brushDiameter = max(12, brushRelativeRadius * shortSide * 2)

        ZStack {
            // Live stroke feedback while brushing
            Canvas { ctx, size in
                guard !activePoints.isEmpty else { return }
                var path = Path()
                let first = CGPoint(x: activePoints[0].x * size.width, y: activePoints[0].y * size.height)
                path.move(to: first)
                for pt in activePoints.dropFirst() {
                    path.addLine(to: CGPoint(x: pt.x * size.width, y: pt.y * size.height))
                }
                if activePoints.count == 1 {
                    let dot = CGRect(x: first.x - brushDiameter / 2, y: first.y - brushDiameter / 2, width: brushDiameter, height: brushDiameter)
                    ctx.fill(Path(ellipseIn: dot), with: .color(Theme.aiPurple.opacity(0.45)))
                } else {
                    ctx.stroke(
                        path,
                        with: .color(Theme.aiPurple.opacity(0.45)),
                        style: StrokeStyle(lineWidth: brushDiameter, lineCap: .round, lineJoin: .round)
                    )
                }
            }

            if let cursor = cursorPoint {
                Circle()
                    .fill(Theme.aiPurple.opacity(0.22))
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                    .frame(width: brushDiameter, height: brushDiameter)
                    .position(x: cursor.x * imageSize.width, y: cursor.y * imageSize.height)
            }
        }
        .frame(width: imageSize.width, height: imageSize.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard imageSize.width > 1, imageSize.height > 1 else { return }
                    let nx = max(0, min(1, value.location.x / imageSize.width))
                    let ny = max(0, min(1, value.location.y / imageSize.height))
                    let norm = CGPoint(x: nx, y: ny)
                    cursorPoint = norm
                    activePoints.append(norm)
                }
                .onEnded { _ in
                    let stroke = EraserStroke(points: activePoints, relativeRadius: brushRelativeRadius)
                    activePoints.removeAll()
                    cursorPoint = nil
                    onCommitStroke(stroke)
                }
        )
    }
}
