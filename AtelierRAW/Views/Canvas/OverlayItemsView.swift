import SwiftUI

/// Renders interactive drag/pinch/rotate text, symbol/sticker, and shape overlays with blend modes and proper undo snapshots.
struct OverlayItemsView: View {
    let items: [OverlayItem]
    let canvasSize: CGSize
    let selectedID: UUID?
    let isInteractive: Bool
    let onSelect: (UUID?) -> Void
    let onEditingBegan: () -> Void
    let onUpdateLive: (OverlayItem) -> Void
    let onEditingEnded: () -> Void
    let onEditText: (OverlayItem) -> Void
    let onDelete: (UUID) -> Void

    var body: some View {
        ZStack {
            ForEach(items) { item in
                SingleOverlayNode(
                    item: item,
                    canvasSize: canvasSize,
                    isSelected: item.id == selectedID && isInteractive,
                    isInteractive: isInteractive,
                    onSelect: { onSelect(item.id) },
                    onEditingBegan: onEditingBegan,
                    onUpdateLive: onUpdateLive,
                    onEditingEnded: onEditingEnded,
                    onEditText: { onEditText(item) },
                    onDelete: { onDelete(item.id) }
                )
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
    }
}

private struct SingleOverlayNode: View {
    let item: OverlayItem
    let canvasSize: CGSize
    let isSelected: Bool
    let isInteractive: Bool
    let onSelect: () -> Void
    let onEditingBegan: () -> Void
    let onUpdateLive: (OverlayItem) -> Void
    let onEditingEnded: () -> Void
    let onEditText: () -> Void
    let onDelete: () -> Void

    @State private var dragStartPos: CGPoint?
    @State private var startScale: CGFloat?
    @State private var startRotation: Double?

    var body: some View {
        let shortSide = min(canvasSize.width, canvasSize.height)
        let center = CGPoint(x: item.position.x * canvasSize.width, y: item.position.y * canvasSize.height)

        content(shortSide: shortSide)
            .opacity(item.opacity)
            .blendMode(item.blendMode.swiftUIMode)
            .shadow(color: item.hasShadow ? .black.opacity(0.6) : .clear, radius: 4, y: 2)
            .padding(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Theme.accent : .clear, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
            )
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Button {
                        onDelete()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                            .background(Circle().fill(Theme.danger))
                    }
                    .offset(x: 10, y: -10)
                }
            }
            .scaleEffect(item.scale)
            .rotationEffect(.degrees(item.rotationDegrees))
            .position(center)
            .allowsHitTesting(isInteractive)
            .onTapGesture {
                if isSelected && item.kind == .text {
                    onEditText()
                } else {
                    onSelect()
                }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        guard canvasSize.width > 1, canvasSize.height > 1 else { return }
                        if dragStartPos == nil {
                            dragStartPos = item.position
                            onEditingBegan()
                            onSelect()
                        }
                        guard let start = dragStartPos else { return }
                        var updated = item
                        updated.position = CGPoint(
                            x: max(0.03, min(0.97, start.x + value.translation.width / canvasSize.width)),
                            y: max(0.03, min(0.97, start.y + value.translation.height / canvasSize.height))
                        )
                        onUpdateLive(updated)
                    }
                    .onEnded { _ in
                        dragStartPos = nil
                        onEditingEnded()
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { mag in
                        if startScale == nil {
                            startScale = item.scale
                            onEditingBegan()
                        }
                        guard let base = startScale else { return }
                        var updated = item
                        updated.scale = max(0.35, min(3.8, base * mag))
                        onUpdateLive(updated)
                    }
                    .onEnded { _ in
                        startScale = nil
                        onEditingEnded()
                    }
            )
            .simultaneousGesture(
                RotationGesture()
                    .onChanged { angle in
                        if startRotation == nil {
                            startRotation = item.rotationDegrees
                            onEditingBegan()
                        }
                        guard let base = startRotation else { return }
                        var updated = item
                        updated.rotationDegrees = base + angle.degrees
                        onUpdateLive(updated)
                    }
                    .onEnded { _ in
                        startRotation = nil
                        onEditingEnded()
                    }
            )
    }

    @ViewBuilder
    private func content(shortSide: CGFloat) -> some View {
        switch item.kind {
        case .text:
            Text(item.text)
                .font(.system(size: max(18, shortSide * 0.075), weight: .bold, design: item.fontStyle.design))
                .foregroundColor(item.color)
                .multilineTextAlignment(.center)
        case .symbol:
            Image(systemName: item.symbolName)
                .font(.system(size: max(24, shortSide * 0.14), weight: .semibold))
                .foregroundColor(item.color)
        case .shape:
            shapeView(radius: max(24, shortSide * 0.10))
        }
    }

    @ViewBuilder
    private func shapeView(radius: CGFloat) -> some View {
        switch item.shapeType {
        case .rectangle:
            Rectangle()
                .fill(item.isFilled ? item.color : .clear)
                .overlay(Rectangle().stroke(item.color, lineWidth: item.isFilled ? 0 : 3))
                .frame(width: radius * 2.3, height: radius * 1.56)
        case .roundedRect:
            RoundedRectangle(cornerRadius: radius * 0.25)
                .fill(item.isFilled ? item.color : .clear)
                .overlay(RoundedRectangle(cornerRadius: radius * 0.25).stroke(item.color, lineWidth: item.isFilled ? 0 : 3))
                .frame(width: radius * 2.3, height: radius * 1.56)
        case .circle:
            Circle()
                .fill(item.isFilled ? item.color : .clear)
                .overlay(Circle().stroke(item.color, lineWidth: item.isFilled ? 0 : 3))
                .frame(width: radius * 2, height: radius * 2)
        case .arrow:
            Image(systemName: "arrow.up.right")
                .font(.system(size: radius * 1.8, weight: .bold))
                .foregroundColor(item.color)
        case .star:
            Image(systemName: item.isFilled ? "star.fill" : "star")
                .font(.system(size: radius * 1.9, weight: .semibold))
                .foregroundColor(item.color)
        case .badge:
            Image(systemName: item.isFilled ? "seal.fill" : "seal")
                .font(.system(size: radius * 1.9, weight: .semibold))
                .foregroundColor(item.color)
        }
    }
}
