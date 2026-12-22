import SwiftUI

/// Interactive brush overlay supporting BOTH Magic Eraser and Clone Stamp with a live 3x Precision Loupe!
struct MagicEraserOverlayView: View {
    let imageSize: CGSize
    let previewImage: UIImage?
    let brushRelativeRadius: CGFloat
    let mode: RetouchSubMode
    let cloneSourcePoint: CGPoint?
    let isPickingSource: Bool
    let onPickSource: (CGPoint) -> Void
    let onCommitEraserStroke: (EraserStroke) -> Void
    let onCommitCloneStroke: (CloneStampStroke) -> Void

    @State private var activePoints: [CGPoint] = []
    @State private var cursorPoint: CGPoint?

    var body: some View {
        let shortSide = min(imageSize.width, imageSize.height)
        let brushDiameter = max(12, brushRelativeRadius * shortSide * 2)
        let accentColor = (mode == .cloneStamp) ? Theme.rawAmber : Theme.aiPurple

        ZStack {
            // Active stroke feedback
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
                    ctx.fill(Path(ellipseIn: dot), with: .color(accentColor.opacity(0.45)))
                } else {
                    ctx.stroke(
                        path,
                        with: .color(accentColor.opacity(0.45)),
                        style: StrokeStyle(lineWidth: brushDiameter, lineCap: .round, lineJoin: .round)
                    )
                }
            }

            // Show Clone Stamp source anchor crosshair
            if mode == .cloneStamp, let src = cloneSourcePoint {
                ZStack {
                    Circle()
                        .stroke(Theme.rawAmber, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .frame(width: 24, height: 24)
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.rawAmber)
                }
                .position(x: src.x * imageSize.width, y: src.y * imageSize.height)
                .allowsHitTesting(false)
            }

            // Live brush ring at finger
            if let cursor = cursorPoint {
                Circle()
                    .fill(accentColor.opacity(0.18))
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                    .frame(width: brushDiameter, height: brushDiameter)
                    .position(x: cursor.x * imageSize.width, y: cursor.y * imageSize.height)
                    .allowsHitTesting(false)

                // Live 3x Precision Loupe floating above the finger so touch never hides pixels
                if let img = previewImage {
                    let loupeSize: CGFloat = 92
                    let targetY = max(loupeSize / 2 + 6, cursor.y * imageSize.height - 76)
                    let targetX = max(loupeSize / 2 + 6, min(imageSize.width - loupeSize / 2 - 6, cursor.x * imageSize.width))

                    precisionLoupe(image: img, normalizedPoint: cursor, loupeSize: loupeSize, ringColor: isPickingSource ? Theme.rawAmber : accentColor)
                        .position(x: targetX, y: targetY)
                        .allowsHitTesting(false)
                }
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
                    if !(mode == .cloneStamp && isPickingSource) {
                        activePoints.append(norm)
                    }
                }
                .onEnded { _ in
                    if mode == .cloneStamp && isPickingSource {
                        if let pt = cursorPoint {
                            onPickSource(pt)
                        }
                    } else if mode == .cloneStamp {
                        if let src = cloneSourcePoint, !activePoints.isEmpty {
                            let stroke = CloneStampStroke(
                                sourcePoint: src,
                                points: activePoints,
                                relativeRadius: brushRelativeRadius
                            )
                            onCommitCloneStroke(stroke)
                        }
                    } else if !activePoints.isEmpty {
                        let stroke = EraserStroke(points: activePoints, relativeRadius: brushRelativeRadius)
                        onCommitEraserStroke(stroke)
                    }
                    activePoints.removeAll()
                    cursorPoint = nil
                }
        )
    }

    @ViewBuilder
    private func precisionLoupe(image: UIImage, normalizedPoint: CGPoint, loupeSize: CGFloat, ringColor: Color) -> some View {
        let zoom: CGFloat = 2.6
        let offsetX = (0.5 - normalizedPoint.x) * imageSize.width * zoom
        let offsetY = (0.5 - normalizedPoint.y) * imageSize.height * zoom

        ZStack {
            Image(uiImage: image)
                .resizable()
                .frame(width: imageSize.width * zoom, height: imageSize.height * zoom)
                .offset(x: offsetX, y: offsetY)
                .frame(width: loupeSize, height: loupeSize)
                .clipShape(Circle())

            // Center crosshair reticle
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white.opacity(0.9))
                .shadow(color: .black, radius: 2)
        }
        .frame(width: loupeSize, height: loupeSize)
        .overlay(Circle().stroke(ringColor, lineWidth: 2.5))
        .shadow(color: .black.opacity(0.65), radius: 8, y: 3)
    }
}
