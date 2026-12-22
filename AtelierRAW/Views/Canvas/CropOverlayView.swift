import SwiftUI

/// Interactive draggable rule-of-thirds crop frame with corner handles and darkened exterior.
struct CropOverlayView: View {
    @Binding var cropRect: NormalizedCropRect
    let containerSize: CGSize
    let aspectRatio: CGFloat? // nil = freeform
    var onEditingBegan: (() -> Void)? = nil
    let onEditingEnded: () -> Void

    @State private var dragStartRect: NormalizedCropRect?

    var body: some View {
        let w = containerSize.width
        let h = containerSize.height
        let frame = CGRect(
            x: cropRect.x * w,
            y: cropRect.y * h,
            width: cropRect.width * w,
            height: cropRect.height * h
        )

        ZStack {
            // Darkened mask outside crop area
            Path { path in
                path.addRect(CGRect(origin: .zero, size: containerSize))
                path.addRect(frame)
            }
            .fill(Color.black.opacity(0.60), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            // Moveable crop frame body
            ZStack {
                // Rule of thirds grid
                Path { path in
                    for i in 1...2 {
                        let gx = frame.width * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: gx, y: 0))
                        path.addLine(to: CGPoint(x: gx, y: frame.height))
                        let gy = frame.height * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: 0, y: gy))
                        path.addLine(to: CGPoint(x: frame.width, y: gy))
                    }
                }
                .stroke(Color.white.opacity(0.45), lineWidth: 0.7)

                Rectangle()
                    .stroke(Color.white, lineWidth: 1.5)

                // L-shaped corner handles
                cornerHandle(x: 0, y: 0, dx: 1, dy: 1, frame: frame)
                cornerHandle(x: frame.width, y: 0, dx: -1, dy: 1, frame: frame)
                cornerHandle(x: 0, y: frame.height, dx: 1, dy: -1, frame: frame)
                cornerHandle(x: frame.width, y: frame.height, dx: -1, dy: -1, frame: frame)
            }
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if dragStartRect == nil {
                            dragStartRect = cropRect
                            onEditingBegan?()
                        }
                        guard let start = dragStartRect, w > 1, h > 1 else { return }
                        var next = start
                        next.x = max(0, min(1 - start.width, start.x + value.translation.width / w))
                        next.y = max(0, min(1 - start.height, start.y + value.translation.height / h))
                        cropRect = next
                    }
                    .onEnded { _ in
                        dragStartRect = nil
                        onEditingEnded()
                    }
            )

            // Invisible draggable corner hit targets
            ForEach(Corner.allCases, id: \.self) { corner in
                Circle()
                    .fill(Color.clear)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .position(cornerPosition(corner, in: frame))
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                if dragStartRect == nil {
                                    dragStartRect = cropRect
                                    onEditingBegan?()
                                }
                                guard let start = dragStartRect, w > 1, h > 1 else { return }
                                resize(corner: corner, start: start, translation: value.translation, size: containerSize)
                            }
                            .onEnded { _ in
                                dragStartRect = nil
                                onEditingEnded()
                            }
                    )
            }
        }
        .frame(width: w, height: h)
    }

    private enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private func cornerPosition(_ corner: Corner, in frame: CGRect) -> CGPoint {
        switch corner {
        case .topLeft: return CGPoint(x: frame.minX, y: frame.minY)
        case .topRight: return CGPoint(x: frame.maxX, y: frame.minY)
        case .bottomLeft: return CGPoint(x: frame.minX, y: frame.maxY)
        case .bottomRight: return CGPoint(x: frame.maxX, y: frame.maxY)
        }
    }

    private func cornerHandle(x: CGFloat, y: CGFloat, dx: CGFloat, dy: CGFloat, frame: CGRect) -> some View {
        let len: CGFloat = min(20, min(frame.width, frame.height) * 0.28)
        return Path { path in
            path.move(to: CGPoint(x: x + dx * len, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + dy * len))
        }
        .stroke(Color.white, style: StrokeStyle(lineWidth: 3.5, lineCap: .square))
    }

    private func resize(corner: Corner, start: NormalizedCropRect, translation: CGSize, size: CGSize) {
        let dx = translation.width / size.width
        let dy = translation.height / size.height
        let minNorm: CGFloat = 0.12

        var left = start.x
        var top = start.y
        var right = start.x + start.width
        var bottom = start.y + start.height

        switch corner {
        case .topLeft:
            left = max(0, min(right - minNorm, start.x + dx))
            top = max(0, min(bottom - minNorm, start.y + dy))
        case .topRight:
            right = min(1, max(left + minNorm, (start.x + start.width) + dx))
            top = max(0, min(bottom - minNorm, start.y + dy))
        case .bottomLeft:
            left = max(0, min(right - minNorm, start.x + dx))
            bottom = min(1, max(top + minNorm, (start.y + start.height) + dy))
        case .bottomRight:
            right = min(1, max(left + minNorm, (start.x + start.width) + dx))
            bottom = min(1, max(top + minNorm, (start.y + start.height) + dy))
        }

        if let targetRatio = aspectRatio, size.height > 0 {
            let newW = (right - left) * size.width
            let desiredH = newW / targetRatio
            let normH = desiredH / size.height
            switch corner {
            case .topLeft, .topRight:
                top = max(0, bottom - normH)
            case .bottomLeft, .bottomRight:
                bottom = min(1, top + normH)
            }
        }

        var updated = NormalizedCropRect(x: left, y: top, width: right - left, height: bottom - top)
        updated.clamp()
        cropRect = updated
    }
}
