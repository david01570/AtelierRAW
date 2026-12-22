import SwiftUI

enum OverlayKind: String, Codable, Equatable {
    case text
    case symbol
    case shape
}

enum OverlayFontStyle: String, CaseIterable, Identifiable, Codable, Equatable {
    case sans = "Moderne"
    case serif = "Éditorial"
    case mono = "Technique"
    case rounded = "Doux"

    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .sans: return .default
        case .serif: return .serif
        case .mono: return .monospaced
        case .rounded: return .rounded
        }
    }

    func uiFont(size: CGFloat, weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let descriptorDesign: UIFontDescriptor.SystemDesign
        switch self {
        case .sans: descriptorDesign = .default
        case .serif: descriptorDesign = .serif
        case .mono: descriptorDesign = .monospaced
        case .rounded: descriptorDesign = .rounded
        }
        if let descriptor = base.fontDescriptor.withDesign(descriptorDesign) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return base
    }
}

enum OverlayShapeType: String, CaseIterable, Identifiable, Codable, Equatable {
    case rectangle
    case roundedRect
    case circle
    case arrow
    case star
    case badge

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .rectangle: return "rectangle"
        case .roundedRect: return "app"
        case .circle: return "circle"
        case .arrow: return "arrow.up.right"
        case .star: return "star.fill"
        case .badge: return "seal.fill"
        }
    }

    var displayName: String {
        switch self {
        case .rectangle: return "Cadre"
        case .roundedRect: return "Arrondi"
        case .circle: return "Cercle"
        case .arrow: return "Flèche"
        case .star: return "Étoile"
        case .badge: return "Badge"
        }
    }
}

struct OverlayItem: Identifiable, Codable, Equatable {
    let id: UUID
    var kind: OverlayKind
    var text: String
    var symbolName: String
    var shapeType: OverlayShapeType
    /// Normalized center position inside the displayed image (0...1).
    var position: CGPoint
    var scale: CGFloat
    var rotationDegrees: Double
    var colorHex: String
    var opacity: Double
    var blendMode: OverlayBlendMode
    var fontStyle: OverlayFontStyle
    var hasShadow: Bool
    var isFilled: Bool

    init(
        id: UUID = UUID(),
        kind: OverlayKind,
        text: String = "AtelierRAW",
        symbolName: String = "sparkles",
        shapeType: OverlayShapeType = .roundedRect,
        position: CGPoint = CGPoint(x: 0.5, y: 0.5),
        scale: CGFloat = 1.0,
        rotationDegrees: Double = 0.0,
        colorHex: String = "#FFFFFF",
        opacity: Double = 1.0,
        blendMode: OverlayBlendMode = .normal,
        fontStyle: OverlayFontStyle = .sans,
        hasShadow: Bool = true,
        isFilled: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.symbolName = symbolName
        self.shapeType = shapeType
        self.position = position
        self.scale = scale
        self.rotationDegrees = rotationDegrees
        self.colorHex = colorHex
        self.opacity = opacity
        self.blendMode = blendMode
        self.fontStyle = fontStyle
        self.hasShadow = hasShadow
        self.isFilled = isFilled
    }

    var color: Color {
        Color(hex: colorHex)
    }

    var uiColor: UIColor {
        UIColor(hex: colorHex)
    }

    static let stickerSymbols: [String] = [
        "sparkles", "camera.aperture", "sun.max.fill", "moon.stars.fill",
        "flame.fill", "bolt.fill", "heart.fill", "star.fill",
        "crown.fill", "leaf.fill", "drop.fill", "location.fill",
        "checkmark.seal.fill", "scope", "film.fill", "wand.and.stars"
    ]

    static let presetColors: [String] = [
        "#FFFFFF", "#0F0F12", "#3B82F6", "#F59E0B",
        "#EF4444", "#22C55E", "#A855F7", "#EC4899"
    ]
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }
}

extension UIColor {
    convenience init(hex: String) {
        var sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitized.hasPrefix("#") {
            sanitized.removeFirst()
        }
        var rgbValue: UInt64 = 0
        Scanner(string: sanitized).scanHexInt64(&rgbValue)

        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        if sanitized.count == 6 {
            r = CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0
            g = CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0
            b = CGFloat(rgbValue & 0x0000FF) / 255.0
        } else {
            r = 1; g = 1; b = 1
        }
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }

    var hexString: String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}
