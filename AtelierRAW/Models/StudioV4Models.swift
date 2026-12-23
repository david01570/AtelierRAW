import Foundation
import CoreGraphics
import SwiftUI

// MARK: - Portrait AI & Face Privacy

enum FacePrivacyBlurStyle: String, CaseIterable, Identifiable, Codable, Equatable {
    case gaussian
    case pixelate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gaussian: return "Flou doux"
        case .pixelate: return "Pixels"
        }
    }
}

struct PortraitRetouchState: Codable, Equatable {
    var skinSmoothing: Double = 0.0        // 0 ... 1
    var faceBrighten: Double = 0.0         // 0 ... 1
    var redEyeCorrection: Bool = false
    var privacyBlurFaces: Bool = false
    var privacyBlurStyle: FacePrivacyBlurStyle = .gaussian
    var privacyBlurStrength: Double = 0.65 // 0.1 ... 1.0

    var isNeutral: Bool {
        skinSmoothing < 0.01 && faceBrighten < 0.01 && !redEyeCorrection && !privacyBlurFaces
    }
}

// MARK: - Cult Analog Film Stock Emulators

enum FilmStockID: String, CaseIterable, Identifiable, Codable, Equatable {
    case none
    case portra400
    case cinestill800t
    case velvia50
    case ektachrome100
    case ilfordHP5
    case triX400

    var id: String { rawValue }

    var name: String {
        switch self {
        case .none: return "Aucune"
        case .portra400: return "Portra 400"
        case .cinestill800t: return "CineStill 800T"
        case .velvia50: return "Velvia 50"
        case .ektachrome100: return "Ektachrome"
        case .ilfordHP5: return "Ilford HP5"
        case .triX400: return "Tri-X 400"
        }
    }

    var badge: String {
        switch self {
        case .none: return "OFF"
        case .portra400: return "K400"
        case .cinestill800t: return "800T"
        case .velvia50: return "RVP50"
        case .ektachrome100: return "E100"
        case .ilfordHP5: return "HP5+"
        case .triX400: return "TX400"
        }
    }

    var accentColor: Color {
        switch self {
        case .none: return Theme.textMuted
        case .portra400: return Color(red: 0.96, green: 0.72, blue: 0.44)
        case .cinestill800t: return Color(red: 0.95, green: 0.36, blue: 0.28)
        case .velvia50: return Color(red: 0.24, green: 0.78, blue: 0.54)
        case .ektachrome100: return Color(red: 0.30, green: 0.62, blue: 0.98)
        case .ilfordHP5: return Color(white: 0.78)
        case .triX400: return Color(white: 0.92)
        }
    }

    var isMonochrome: Bool {
        self == .ilfordHP5 || self == .triX400
    }
}

struct FilmStockRecipe {
    let exposure: Double
    let contrast: Double
    let saturation: Double
    let vibrance: Double
    let temperature: Double
    let tint: Double
    let fade: Double
    let grain: Double
    let halation: Double
    let vignette: Double
    let shadowTint: ColorWheelValue
    let highlightTint: ColorWheelValue
    let forceBW: Bool

    static func recipe(for stock: FilmStockID) -> FilmStockRecipe? {
        switch stock {
        case .none:
            return nil
        case .portra400:
            return FilmStockRecipe(
                exposure: 0.14, contrast: -0.06, saturation: -0.08, vibrance: 0.16,
                temperature: 12, tint: 4, fade: 0.12, grain: 0.22, halation: 0.0, vignette: 0.10,
                shadowTint: ColorWheelValue(hue: 0.54, saturation: 0.10),
                highlightTint: ColorWheelValue(hue: 0.09, saturation: 0.16),
                forceBW: false
            )
        case .cinestill800t:
            return FilmStockRecipe(
                exposure: -0.05, contrast: 0.18, saturation: 0.04, vibrance: 0.12,
                temperature: -22, tint: -2, fade: 0.06, grain: 0.30, halation: 0.62, vignette: 0.24,
                shadowTint: ColorWheelValue(hue: 0.52, saturation: 0.26),
                highlightTint: ColorWheelValue(hue: 0.05, saturation: 0.20),
                forceBW: false
            )
        case .velvia50:
            return FilmStockRecipe(
                exposure: -0.04, contrast: 0.22, saturation: 0.26, vibrance: 0.38,
                temperature: 4, tint: 6, fade: 0.0, grain: 0.08, halation: 0.0, vignette: 0.18,
                shadowTint: ColorWheelValue(hue: 0.64, saturation: 0.12),
                highlightTint: ColorWheelValue(hue: 0.10, saturation: 0.08),
                forceBW: false
            )
        case .ektachrome100:
            return FilmStockRecipe(
                exposure: 0.06, contrast: 0.16, saturation: 0.10, vibrance: 0.22,
                temperature: -12, tint: -4, fade: 0.02, grain: 0.14, halation: 0.08, vignette: 0.14,
                shadowTint: ColorWheelValue(hue: 0.60, saturation: 0.16),
                highlightTint: ColorWheelValue(hue: 0.55, saturation: 0.08),
                forceBW: false
            )
        case .ilfordHP5:
            return FilmStockRecipe(
                exposure: 0.08, contrast: 0.14, saturation: -1.0, vibrance: 0.0,
                temperature: 0, tint: 0, fade: 0.16, grain: 0.34, halation: 0.0, vignette: 0.16,
                shadowTint: ColorWheelValue(), highlightTint: ColorWheelValue(),
                forceBW: true
            )
        case .triX400:
            return FilmStockRecipe(
                exposure: 0.0, contrast: 0.34, saturation: -1.0, vibrance: 0.0,
                temperature: 0, tint: 0, fade: 0.04, grain: 0.42, halation: 0.0, vignette: 0.24,
                shadowTint: ColorWheelValue(), highlightTint: ColorWheelValue(),
                forceBW: true
            )
        }
    }
}

// MARK: - Movable Vignette (subject-centered)

struct MovableVignetteState: Codable, Equatable {
    var intensity: Double = 0.0   // -1 (white) ... +1 (dark)
    var radius: Double = 0.72     // 0.2 ... 1.5 relative to short side
    var softness: Double = 0.65   // 0.1 ... 1.0 (falloff)
    var centerX: Double = 0.5     // 0 ... 1
    var centerY: Double = 0.5     // 0 ... 1

    var isNeutral: Bool {
        abs(intensity) < 0.004
    }
}

// MARK: - Visual Snapshots (Named Edit Variants)

struct SnapshotEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    let state: EditState

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), state: EditState) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.state = state
    }
}

// MARK: - Extracted Color Palette

struct PaletteSwatch: Identifiable, Equatable {
    var id: String { hex }
    let hex: String
    let red: Double
    let green: Double
    let blue: Double
    let weight: Double

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1.0)
    }
}

// MARK: - EXIF / GPS Privacy Editor Policy

struct MetadataExportPolicy: Equatable {
    var stripGPS: Bool = true
    var stripDeviceDetails: Bool = false
    var author: String = ""
    var copyright: String = ""
    var caption: String = ""
}

// MARK: - Compare Display Mode

enum CompareDisplayMode: String, CaseIterable, Identifiable {
    case off
    case split
    case sideBySide

    var id: String { rawValue }
}

// MARK: - Smart Auto Analysis Report

struct SmartAutoReport: Equatable {
    let summaryLine: String
    let details: [String]
}
