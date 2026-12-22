import SwiftUI
import UIKit

/// Lightroom-inspired precision studio slider with zero-center detent, tabular readout,
/// haptic snap on default value, and double-tap to reset.
struct ProSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var defaultValue: Double = 0.0
    var unit: String = ""
    var accent: Color = Theme.accent
    var precision: Int = 0
    var scaleDisplay: Double = 100.0
    var onEditingBegan: (() -> Void)? = nil
    var onEditingEnded: (() -> Void)? = nil

    @State private var isDragging = false
    @State private var lastCrossedDefault = false

    private var formattedValue: String {
        let display = value * scaleDisplay
        let formatted: String
        if precision == 0 {
            let rounded = Int(round(display))
            formatted = (range.lowerBound < 0 && rounded > 0) ? "+\(rounded)" : "\(rounded)"
        } else {
            let fmt = "%.\(precision)f"
            let raw = String(format: fmt, display)
            formatted = (range.lowerBound < 0 && display > 0.005) ? "+\(raw)" : raw
        }
        return unit.isEmpty ? formatted : "\(formatted)\(unit)"
    }

    private var isModified: Bool {
        abs(value - defaultValue) > 0.001
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isDragging ? Theme.textPrimary : (isModified ? Theme.textPrimary : Theme.textSecondary))
                    if isModified {
                        Circle()
                            .fill(accent)
                            .frame(width: 4, height: 4)
                    }
                }
                Spacer()
                Text(formattedValue)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(isModified ? accent : Theme.textSecondary)
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let span = max(0.0001, range.upperBound - range.lowerBound)
                let normValue = CGFloat((value - range.lowerBound) / span)
                let normDefault = CGFloat((defaultValue - range.lowerBound) / span)
                let thumbX = width * normValue
                let anchorX = width * normDefault

                ZStack(alignment: .leading) {
                    // Base rail
                    Capsule()
                        .fill(Theme.surfaceElevated)
                        .frame(height: 3)

                    // Active fill from default anchor to current value
                    Capsule()
                        .fill(accent)
                        .frame(width: max(0, abs(thumbX - anchorX)), height: 3)
                        .offset(x: min(thumbX, anchorX))

                    // Default center notch
                    if defaultValue > range.lowerBound && defaultValue < range.upperBound {
                        Rectangle()
                            .fill(Color.white.opacity(0.45))
                            .frame(width: 1.5, height: 9)
                            .offset(x: anchorX - 0.75)
                    }

                    // Thumb handle
                    Circle()
                        .fill(Color.white)
                        .frame(width: isDragging ? 18 : 14, height: isDragging ? 18 : 14)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                        .overlay(
                            Circle()
                                .stroke(isDragging ? accent : Color.clear, lineWidth: 2)
                        )
                        .offset(x: thumbX - (isDragging ? 9 : 7))
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                isDragging = true
                                onEditingBegan?()
                            }
                            let clamped = max(0, min(1, gesture.location.x / width))
                            var newValue = range.lowerBound + Double(clamped) * span

                            // Subtle magnetic snap to default value
                            let snapThreshold = span * 0.018
                            if abs(newValue - defaultValue) < snapThreshold {
                                newValue = defaultValue
                                if !lastCrossedDefault {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    lastCrossedDefault = true
                                }
                            } else {
                                lastCrossedDefault = false
                            }

                            value = newValue
                        }
                        .onEnded { _ in
                            isDragging = false
                            onEditingEnded?()
                        }
                )
            }
            .frame(height: 24)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onEditingBegan?()
            withAnimation(.easeOut(duration: 0.16)) {
                value = defaultValue
            }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            onEditingEnded?()
        }
    }
}
