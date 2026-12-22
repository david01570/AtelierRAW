import Foundation
import CoreGraphics
import SwiftUI

// MARK: - Tone Curves (Master + R / G / B)

enum ToneCurveChannel: String, CaseIterable, Identifiable, Codable, Equatable {
    case master
    case red
    case green
    case blue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .master: return "RVB"
        case .red: return "R"
        case .green: return "V"
        case .blue: return "B"
        }
    }

    var color: Color {
        switch self {
        case .master: return .white
        case .red: return Color(red: 0.96, green: 0.30, blue: 0.30)
        case .green: return Color(red: 0.25, green: 0.85, blue: 0.45)
        case .blue: return Color(red: 0.32, green: 0.60, blue: 1.0)
        }
    }
}

/// 5-point normalized tone curve: X is fixed at [0, 0.25, 0.5, 0.75, 1.0] and Y is in [0, 1].
struct ToneCurvePoints: Codable, Equatable {
    var y0: Double = 0.0
    var y1: Double = 0.25
    var y2: Double = 0.50
    var y3: Double = 0.75
    var y4: Double = 1.0

    static let linear = ToneCurvePoints()

    var values: [Double] {
        get { [y0, y1, y2, y3, y4] }
        set {
            guard newValue.count == 5 else { return }
            y0 = max(0, min(1, newValue[0]))
            y1 = max(0, min(1, newValue[1]))
            y2 = max(0, min(1, newValue[2]))
            y3 = max(0, min(1, newValue[3]))
            y4 = max(0, min(1, newValue[4]))
        }
    }

    var isLinear: Bool {
        abs(y0) < 0.002 &&
        abs(y1 - 0.25) < 0.002 &&
        abs(y2 - 0.50) < 0.002 &&
        abs(y3 - 0.75) < 0.002 &&
        abs(y4 - 1.0) < 0.002
    }

    /// Evaluates a smooth monotonic Catmull-Rom spline at x in [0, 1].
    func evaluate(_ x: Double) -> Double {
        let clampedX = max(0.0, min(1.0, x))
        let ys = [y0, y1, y2, y3, y4]
        let scaled = clampedX * 4.0
        let i = min(3, Int(floor(scaled)))
        let t = scaled - Double(i)

        let p0 = ys[max(0, i - 1)]
        let p1 = ys[i]
        let p2 = ys[min(4, i + 1)]
        let p3 = ys[min(4, i + 2)]

        let t2 = t * t
        let t3 = t2 * t
        let value = 0.5 * (
            (2.0 * p1) +
            (-p0 + p2) * t +
            (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
            (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
        )
        return max(0.0, min(1.0, value))
    }
}

struct ToneCurvesState: Codable, Equatable {
    var master: ToneCurvePoints = .linear
    var red: ToneCurvePoints = .linear
    var green: ToneCurvePoints = .linear
    var blue: ToneCurvePoints = .linear

    var isNeutral: Bool {
        master.isLinear && red.isLinear && green.isLinear && blue.isLinear
    }

    func curve(for channel: ToneCurveChannel) -> ToneCurvePoints {
        switch channel {
        case .master: return master
        case .red: return red
        case .green: return green
        case .blue: return blue
        }
    }

    mutating func setCurve(_ curve: ToneCurvePoints, for channel: ToneCurveChannel) {
        switch channel {
        case .master: master = curve
        case .red: red = curve
        case .green: green = curve
        case .blue: blue = curve
        }
    }
}

// MARK: - 8-Band HSL Color Mixer

enum HSLColorBand: String, CaseIterable, Identifiable, Codable, Equatable {
    case red
    case orange
    case yellow
    case green
    case cyan
    case blue
    case purple
    case magenta

    var id: String { rawValue }

    var title: String {
        switch self {
        case .red: return "Rouge"
        case .orange: return "Orange"
        case .yellow: return "Jaune"
        case .green: return "Vert"
        case .cyan: return "Cyan"
        case .blue: return "Bleu"
        case .purple: return "Violet"
        case .magenta: return "Magenta"
        }
    }

    /// Center hue angle in degrees [0, 360).
    var centerHueDegrees: Double {
        switch self {
        case .red: return 0
        case .orange: return 30
        case .yellow: return 60
        case .green: return 120
        case .cyan: return 180
        case .blue: return 225
        case .purple: return 275
        case .magenta: return 320
        }
    }

    var swatchColor: Color {
        Color(hue: centerHueDegrees / 360.0, saturation: 0.85, brightness: 0.95)
    }
}

struct HSLAdjustment: Codable, Equatable {
    var hue: Double = 0.0         // -1 ... +1 (mapped to ±35°)
    var saturation: Double = 0.0  // -1 ... +1
    var luminance: Double = 0.0   // -1 ... +1

    var isNeutral: Bool {
        abs(hue) < 0.002 && abs(saturation) < 0.002 && abs(luminance) < 0.002
    }
}

struct HSLColorMixer: Codable, Equatable {
    var red = HSLAdjustment()
    var orange = HSLAdjustment()
    var yellow = HSLAdjustment()
    var green = HSLAdjustment()
    var cyan = HSLAdjustment()
    var blue = HSLAdjustment()
    var purple = HSLAdjustment()
    var magenta = HSLAdjustment()

    var isNeutral: Bool {
        red.isNeutral && orange.isNeutral && yellow.isNeutral && green.isNeutral &&
        cyan.isNeutral && blue.isNeutral && purple.isNeutral && magenta.isNeutral
    }

    func adjustment(for band: HSLColorBand) -> HSLAdjustment {
        switch band {
        case .red: return red
        case .orange: return orange
        case .yellow: return yellow
        case .green: return green
        case .cyan: return cyan
        case .blue: return blue
        case .purple: return purple
        case .magenta: return magenta
        }
    }

    mutating func setAdjustment(_ value: HSLAdjustment, for band: HSLColorBand) {
        switch band {
        case .red: red = value
        case .orange: orange = value
        case .yellow: yellow = value
        case .green: green = value
        case .cyan: cyan = value
        case .blue: blue = value
        case .purple: purple = value
        case .magenta: magenta = value
        }
    }

    var allBands: [(HSLColorBand, HSLAdjustment)] {
        [
            (.red, red),
            (.orange, orange),
            (.yellow, yellow),
            (.green, green),
            (.cyan, cyan),
            (.blue, blue),
            (.purple, purple),
            (.magenta, magenta)
        ]
    }
}

// MARK: - 3-Way Color Grading (Split Toning)

struct ColorWheelValue: Codable, Equatable {
    /// Hue in [0, 1].
    var hue: Double = 0.0
    /// Saturation / strength in [0, 1].
    var saturation: Double = 0.0

    var isNeutral: Bool {
        saturation < 0.005
    }

    var displayColor: Color {
        Color(hue: hue, saturation: max(0.05, saturation), brightness: 1.0)
    }

    func rgbTint() -> (Double, Double, Double) {
        guard saturation > 0.001 else { return (0, 0, 0) }
        let h6 = (hue.truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0) * 6.0
        let i = Int(floor(h6)) % 6
        let f = h6 - floor(h6)
        let q = 1.0 - f
        let r: Double
        let g: Double
        let b: Double
        switch i {
        case 0: (r, g, b) = (1, f, 0)
        case 1: (r, g, b) = (q, 1, 0)
        case 2: (r, g, b) = (0, 1, f)
        case 3: (r, g, b) = (0, q, 1)
        case 4: (r, g, b) = (f, 0, 1)
        default: (r, g, b) = (1, 0, q)
        }
        let avg = (r + g + b) / 3.0
        return ((r - avg) * saturation, (g - avg) * saturation, (b - avg) * saturation)
    }
}

struct ColorGradingState: Codable, Equatable {
    var shadows = ColorWheelValue()
    var midtones = ColorWheelValue()
    var highlights = ColorWheelValue()
    var balance: Double = 0.0 // -1 (shadows bias) ... +1 (highlights bias)

    var isNeutral: Bool {
        shadows.isNeutral && midtones.isNeutral && highlights.isNeutral
    }
}

// MARK: - Local AI Mask Adjustments (Subject vs Background)

enum LocalMaskTarget: String, CaseIterable, Identifiable, Codable, Equatable {
    case subject
    case background

    var id: String { rawValue }

    var title: String {
        switch self {
        case .subject: return "Sujet IA"
        case .background: return "Fond IA"
        }
    }

    var systemImage: String {
        switch self {
        case .subject: return "person.crop.circle.fill"
        case .background: return "photo.artframe"
        }
    }
}

struct LocalMaskAdjustment: Codable, Equatable {
    var exposure: Double = 0.0     // -2 ... +2
    var contrast: Double = 0.0     // -1 ... +1
    var temperature: Double = 0.0  // -80 ... +80
    var saturation: Double = 0.0   // -1 ... +1
    var vibrance: Double = 0.0     // -1 ... +1
    var sharpness: Double = 0.0    // 0 ... 1.5
    var clarity: Double = 0.0      // -1 ... +1

    var isNeutral: Bool {
        abs(exposure) < 0.002 &&
        abs(contrast) < 0.002 &&
        abs(temperature) < 0.1 &&
        abs(saturation) < 0.002 &&
        abs(vibrance) < 0.002 &&
        abs(sharpness) < 0.002 &&
        abs(clarity) < 0.002
    }
}

// MARK: - Clone Stamp Stroke

struct CloneStampStroke: Identifiable, Codable, Equatable {
    let id: UUID
    /// Normalized source anchor (0...1, origin top-left) where cloning starts.
    var sourcePoint: CGPoint
    /// Normalized destination brush points (0...1, origin top-left).
    var points: [CGPoint]
    /// Brush radius relative to image shorter side.
    var relativeRadius: CGFloat
    /// Hardness (0 = soft feathered edge, 1 = crisp).
    var opacity: CGFloat

    init(
        id: UUID = UUID(),
        sourcePoint: CGPoint,
        points: [CGPoint],
        relativeRadius: CGFloat,
        opacity: CGFloat = 0.92
    ) {
        self.id = id
        self.sourcePoint = sourcePoint
        self.points = points
        self.relativeRadius = relativeRadius
        self.opacity = opacity
    }
}

// MARK: - Overlay Blend Modes

enum OverlayBlendMode: String, CaseIterable, Identifiable, Codable, Equatable {
    case normal
    case multiply
    case screen
    case overlay
    case softLight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .multiply: return "Produit"
        case .screen: return "Écran"
        case .overlay: return "Incrust."
        case .softLight: return "Tamisée"
        }
    }

    var swiftUIMode: BlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .softLight: return .softLight
        }
    }

    var cgMode: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .screen: return .screen
        case .overlay: return .overlay
        case .softLight: return .softLight
        }
    }
}

// MARK: - Gallery Frame & EXIF Watermark

enum FrameStyle: String, CaseIterable, Identifiable, Codable, Equatable {
    case none
    case galleryWhite
    case studioDark
    case polaroidEXIF

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Aucun"
        case .galleryWhite: return "Galerie blanc"
        case .studioDark: return "Studio noir"
        case .polaroidEXIF: return "Polaroid EXIF"
        }
    }
}

struct FrameSettings: Codable, Equatable {
    var style: FrameStyle = .none
    var borderWidthFraction: Double = 0.045 // 0.01 ... 0.12
    var showEXIF: Bool = true
    var watermarkText: String = ""

    var isActive: Bool {
        style != .none || !watermarkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Codable Helper for Custom LUT Metadata

struct ActiveLUTReference: Codable, Equatable {
    let fileName: String
    let displayName: String
    var intensity: Double = 1.0
}
