import Foundation
import CoreGraphics

// MARK: - Gradient Masks (Linear & Radial, Lightroom-style)

enum GradientMaskKind: String, Codable, Equatable, CaseIterable, Identifiable {
    case linear
    case radial

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linear: return "Linéaire"
        case .radial: return "Radial"
        }
    }

    var systemImage: String {
        switch self {
        case .linear: return "rectangle.bottomhalf.inset.filled"
        case .radial: return "circle.circle"
        }
    }
}

struct LinearGradientMaskState: Codable, Equatable {
    var isEnabled: Bool = false
    /// Normalized top-left coordinates (0...1). Full effect at `start`, fades to zero at `end`.
    var startPoint: CGPoint = CGPoint(x: 0.5, y: 0.05)
    var endPoint: CGPoint = CGPoint(x: 0.5, y: 0.52)
    var invert: Bool = false
    var adjustment: LocalMaskAdjustment = LocalMaskAdjustment()

    var isActive: Bool {
        isEnabled && !adjustment.isNeutral
    }
}

struct RadialGradientMaskState: Codable, Equatable {
    var isEnabled: Bool = false
    /// Normalized center (0...1, origin top-left).
    var center: CGPoint = CGPoint(x: 0.5, y: 0.5)
    /// Normalized radius relative to image shorter side.
    var radius: Double = 0.36
    /// Feather softness (0.05 = crisp edge, 1.0 = ultra soft falloff).
    var feather: Double = 0.55
    /// When false, affects inside the ellipse; when true, affects outside (spotlight vignette).
    var invert: Bool = false
    var adjustment: LocalMaskAdjustment = LocalMaskAdjustment()

    var isActive: Bool {
        isEnabled && !adjustment.isNeutral
    }
}

// MARK: - Optics, Perspective Keystone & Tilt-Shift

struct OpticsState: Codable, Equatable {
    /// Vertical keystone correction (-1 ... +1) to straighten converging buildings.
    var perspectiveVertical: Double = 0.0
    /// Horizontal keystone correction (-1 ... +1).
    var perspectiveHorizontal: Double = 0.0
    /// Radial lens distortion correction (-1 pincushion ... +1 barrel).
    var lensDistortion: Double = 0.0
    /// Directional Tilt-Shift miniature blur effect.
    var tiltShiftEnabled: Bool = false
    /// Normalized vertical focus center (0 = top, 1 = bottom).
    var tiltShiftCenterY: Double = 0.5
    /// Normalized sharp band half-height (0.05 ... 0.45).
    var tiltShiftBandWidth: Double = 0.16
    /// Maximum blur radius in pixels for out-of-focus regions.
    var tiltShiftBlurRadius: Double = 14.0

    var isNeutral: Bool {
        abs(perspectiveVertical) < 0.003 &&
        abs(perspectiveHorizontal) < 0.003 &&
        abs(lensDistortion) < 0.003 &&
        !tiltShiftEnabled
    }
}

// MARK: - Creative Studio (Halation, Subject Rim/Shadow, Double Exposure)

struct CreativeStudioState: Codable, Equatable {
    /// CineStill-style warm red-orange halation around bright highlights (0 ... 1).
    var halation: Double = 0.0
    /// Studio cutout subject outline width in pixels relative to image short side (0 ... 0.03).
    var subjectOutlineWidth: Double = 0.0
    var subjectOutlineColorHex: String = "#FFFFFF"
    /// Soft drop shadow behind AI-cutout subject (0 ... 1).
    var subjectDropShadow: Double = 0.0
    /// Double exposure blend settings (when a 2nd photo is loaded in ViewModel).
    var doubleExposureOpacity: Double = 0.55
    var doubleExposureBlendMode: OverlayBlendMode = .screen

    var hasSubjectStyling: Bool {
        subjectOutlineWidth > 0.001 || subjectDropShadow > 0.005
    }
}

// MARK: - Auto Ultra-HD & Optimal Processing Mode

struct AutoUHDState: Codable, Equatable {
    var isEnabled: Bool = false
    /// Strength of optimal micro-contrast, denoise, and edge reconstruction (0 ... 1).
    var intensity: Double = 0.78
    /// When enabled, automatically promotes export to progressive 2x Ultra-HD (capped safely at 8192 px).
    var boostResolution2x: Bool = true
}
