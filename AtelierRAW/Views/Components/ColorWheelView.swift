import SwiftUI
import UIKit

/// Tactile hue/saturation color wheel used for 3-way Split Toning / Color Grading.
struct ColorWheelView: View {
    let title: String
    @Binding var value: ColorWheelValue
    var diameter: CGFloat = 86
    var onEditingBegan: (() -> Void)? = nil
    var onEditingEnded: (() -> Void)? = nil

    @State private var isDragging = false

    var body: some View {
        let radius = diameter / 2.0
        let angle = value.hue * 2.0 * .pi
        let dist = CGFloat(value.saturation) * (radius - 6)
        let puckX = cos(angle) * dist
        let puckY = sin(angle) * dist

        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                Color(hue: 0.0, saturation: 0.85, brightness: 0.95),
                                Color(hue: 0.167, saturation: 0.85, brightness: 0.95),
                                Color(hue: 0.333, saturation: 0.85, brightness: 0.95),
                                Color(hue: 0.5, saturation: 0.85, brightness: 0.95),
                                Color(hue: 0.667, saturation: 0.85, brightness: 0.95),
                                Color(hue: 0.833, saturation: 0.85, brightness: 0.95),
                                Color(hue: 1.0, saturation: 0.85, brightness: 0.95)
                            ]),
                            center: .center
                        )
                    )
                    .overlay(
                        RadialGradient(
                            gradient: Gradient(colors: [Color(white: 0.16), Color.clear]),
                            center: .center,
                            startRadius: 0,
                            endRadius: radius
                        )
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(value.isNeutral ? 0.15 : 0.45), lineWidth: 1)
                    )

                // Center crosshair
                Circle()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 3, height: 3)

                // Interactive puck
                Circle()
                    .fill(value.displayColor)
                    .frame(width: isDragging ? 18 : 14, height: isDragging ? 18 : 14)
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.8))
                    .shadow(color: .black.opacity(0.55), radius: 3)
                    .offset(x: puckX, y: puckY)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            onEditingBegan?()
                        }
                        let dx = gesture.location.x - radius
                        let dy = gesture.location.y - radius
                        let mag = hypot(dx, dy)
                        let sat = max(0, min(1, Double(mag / (radius - 6))))
                        var hue = Double(atan2(dy, dx)) / (2.0 * .pi)
                        if hue < 0 { hue += 1.0 }
                        value = ColorWheelValue(hue: hue, saturation: sat < 0.06 ? 0.0 : sat)
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingEnded?()
                    }
            )
            .onTapGesture(count: 2) {
                onEditingBegan?()
                withAnimation(.easeOut(duration: 0.16)) {
                    value = ColorWheelValue(hue: 0, saturation: 0)
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onEditingEnded?()
            }

            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(value.isNeutral ? Theme.textSecondary : Theme.textPrimary)
                if !value.isNeutral {
                    Text("\(Int(round(value.saturation * 100)))")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.accent)
                }
            }
        }
    }
}
