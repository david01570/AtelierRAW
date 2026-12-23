import Foundation
import CoreGraphics

/// Represents a single normalized brush stroke for the Magic Eraser mask.
struct EraserStroke: Identifiable, Codable, Equatable {
    let id: UUID
    /// Points in normalized image coordinates (0...1, origin top-left).
    var points: [CGPoint]
    /// Brush diameter expressed as a fraction of the image's shorter side (e.g. 0.05 = 5%).
    var relativeRadius: CGFloat

    init(id: UUID = UUID(), points: [CGPoint], relativeRadius: CGFloat) {
        self.id = id
        self.points = points
        self.relativeRadius = relativeRadius
    }
}

/// Background replacement mode when AI background removal is active.
enum BackgroundReplacementMode: String, CaseIterable, Identifiable, Codable, Equatable {
    case original
    case transparent
    case solidWhite
    case solidBlack
    case studioGray
    case customColor
    case portraitBlur

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .original: return "Original"
        case .transparent: return "Transparent"
        case .solidWhite: return "Blanc"
        case .solidBlack: return "Noir"
        case .studioGray: return "Studio"
        case .customColor: return "Couleur"
        case .portraitBlur: return "Flou IA"
        }
    }
}

/// Non-destructive crop rectangle normalized in [0, 1] with origin at top-left.
struct NormalizedCropRect: Codable, Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var width: CGFloat = 1
    var height: CGFloat = 1

    static let full = NormalizedCropRect(x: 0, y: 0, width: 1, height: 1)

    var isFull: Bool {
        abs(x) < 0.001 && abs(y) < 0.001 && abs(width - 1) < 0.001 && abs(height - 1) < 0.001
    }

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    mutating func clamp() {
        width = max(0.08, min(1, width))
        height = max(0.08, min(1, height))
        x = max(0, min(1 - width, x))
        y = max(0, min(1 - height, y))
    }
}

/// Lossless upscaling mode.
enum UpscaleFactor: Int, CaseIterable, Identifiable, Codable, Equatable {
    case none = 1
    case x2 = 2
    case x4 = 4

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .none: return "1×"
        case .x2: return "2×"
        case .x4: return "4×"
        }
    }

    var subtitle: String {
        switch self {
        case .none: return "Native"
        case .x2: return "HD+"
        case .x4: return "Ultra"
        }
    }
}

/// Complete non-destructive editing pipeline state (v2.0, fully Codable for presets & recent projects).
struct EditState: Codable, Equatable {
    // MARK: - RAW Develop (CIRAWFilter)
    var rawBoost: Double = 0.5            // 0...1
    var rawShadowBias: Double = 0.0       // -1...1
    var rawLocalToneMap: Double = 0.0     // 0...1
    var rawLuminanceNoise: Double = 0.15  // 0...1
    var rawColorNoise: Double = 0.25      // 0...1
    var rawDetail: Double = 0.0           // 0...1
    var rawLensCorrection: Bool = true

    // MARK: - Light / Lumière
    var exposure: Double = 0.0            // -3.0 ... +3.0 EV
    var contrast: Double = 0.0            // -1.0 ... +1.0
    var highlights: Double = 0.0          // -1.0 ... +1.0
    var shadows: Double = 0.0             // -1.0 ... +1.0
    var whites: Double = 0.0              // -1.0 ... +1.0
    var blacks: Double = 0.0              // -1.0 ... +1.0
    var brightness: Double = 0.0          // -0.5 ... +0.5
    var gamma: Double = 0.0               // -1.0 ... +1.0

    // MARK: - Color / Couleur
    var temperature: Double = 0.0         // -100 ... +100
    var tint: Double = 0.0                // -100 ... +100
    var vibrance: Double = 0.0            // -1.0 ... +1.0
    var saturation: Double = 0.0          // -1.0 ... +1.0
    var hue: Double = 0.0                 // -180 ... +180 degrees
    var blackAndWhite: Bool = false

    // MARK: - Pro Color (v2.0): Curves, HSL 8-band, Color Grading 3-way, .cube LUT
    var toneCurves: ToneCurvesState = ToneCurvesState()
    var hslMixer: HSLColorMixer = HSLColorMixer()
    var colorGrading: ColorGradingState = ColorGradingState()
    var activeLUT: ActiveLUTReference? = nil

    // MARK: - Detail / Détail
    var sharpness: Double = 0.0           // 0 ... 2.0
    var clarity: Double = 0.0             // -1.0 ... +1.0
    var dehaze: Double = 0.0              // -1.0 (mist) ... +1.0 (clear)
    var noiseReduction: Double = 0.0      // 0 ... 1.0

    // MARK: - Effects / Effets
    var vignette: Double = 0.0            // -1.0 ... +1.0
    var movableVignette: MovableVignetteState = MovableVignetteState()
    var grain: Double = 0.0               // 0 ... 1.0
    var fade: Double = 0.0                // 0 ... 1.0
    var bloom: Double = 0.0               // 0 ... 1.0

    // MARK: - Preset Filter & Cult Film Stocks (v4.0)
    var selectedPresetID: String = FilterPreset.noneID
    var presetIntensity: Double = 1.0     // 0 ... 1.0
    var filmStock: FilmStockID = .none
    var filmStockIntensity: Double = 1.0  // 0 ... 1.0

    // MARK: - Geometry / Crop & Transform
    var straightenDegrees: Double = 0.0   // -45 ... +45
    var quarterTurns: Int = 0             // 0, 1, 2, 3
    var flipHorizontal: Bool = false
    var flipVertical: Bool = false
    var cropRect: NormalizedCropRect = .full

    // MARK: - Optics, Perspective & Tilt-Shift (v3.0)
    var optics: OpticsState = OpticsState()

    // MARK: - AI, Portrait (v4.0), Local Masks, Gradients, Clone Stamp & Lossless Upscale
    var backgroundMode: BackgroundReplacementMode = .original
    var backgroundBlurRadius: Double = 22.0
    var backgroundColorHex: String = "#1E293B"
    var portrait: PortraitRetouchState = PortraitRetouchState()
    var subjectMaskAdjustment: LocalMaskAdjustment = LocalMaskAdjustment()
    var backgroundMaskAdjustment: LocalMaskAdjustment = LocalMaskAdjustment()
    var linearGradientMask: LinearGradientMaskState = LinearGradientMaskState()
    var radialGradientMask: RadialGradientMaskState = RadialGradientMaskState()
    var eraserStrokes: [EraserStroke] = []
    var cloneStrokes: [CloneStampStroke] = []
    var autoUHD: AutoUHDState = AutoUHDState()
    var creativeStudio: CreativeStudioState = CreativeStudioState()
    var upscaleFactor: UpscaleFactor = .none
    var upscaleEdgeRecovery: Double = 0.45 // 0 ... 1.0

    // MARK: - Layers, Palette Banner & Gallery Frame
    var overlayItems: [OverlayItem] = []
    var frameSettings: FrameSettings = FrameSettings()
    var showPaletteBanner: Bool = false

    var hasColorOrToneChanges: Bool {
        exposure != 0 || contrast != 0 || highlights != 0 || shadows != 0 ||
        whites != 0 || blacks != 0 || brightness != 0 || gamma != 0 ||
        temperature != 0 || tint != 0 || vibrance != 0 || saturation != 0 ||
        hue != 0 || blackAndWhite || sharpness != 0 || clarity != 0 || dehaze != 0 ||
        noiseReduction != 0 || vignette != 0 || !movableVignette.isNeutral ||
        grain != 0 || fade != 0 || bloom != 0 || creativeStudio.halation > 0.005 ||
        selectedPresetID != FilterPreset.noneID || filmStock != .none ||
        !toneCurves.isNeutral || !hslMixer.isNeutral || !colorGrading.isNeutral || activeLUT != nil
    }

    var hasProColorChanges: Bool {
        !toneCurves.isNeutral || !hslMixer.isNeutral || !colorGrading.isNeutral || activeLUT != nil
    }

    var hasLocalMaskChanges: Bool {
        !subjectMaskAdjustment.isNeutral || !backgroundMaskAdjustment.isNeutral
    }

    var hasGeometryChanges: Bool {
        abs(straightenDegrees) > 0.01 || quarterTurns != 0 ||
        flipHorizontal || flipVertical || !cropRect.isFull || !optics.isNeutral
    }

    var isModified: Bool {
        self != EditState()
    }

    mutating func resetAdjustmentsOnly() {
        exposure = 0
        contrast = 0
        highlights = 0
        shadows = 0
        whites = 0
        blacks = 0
        brightness = 0
        gamma = 0
        temperature = 0
        tint = 0
        vibrance = 0
        saturation = 0
        hue = 0
        blackAndWhite = false
        sharpness = 0
        clarity = 0
        dehaze = 0
        noiseReduction = 0
        vignette = 0
        movableVignette = MovableVignetteState()
        grain = 0
        fade = 0
        bloom = 0
        selectedPresetID = FilterPreset.noneID
        presetIntensity = 1.0
        filmStock = .none
        filmStockIntensity = 1.0
    }

    mutating func resetProColor() {
        toneCurves = ToneCurvesState()
        hslMixer = HSLColorMixer()
        colorGrading = ColorGradingState()
        activeLUT = nil
    }

    mutating func resetGeometry() {
        straightenDegrees = 0
        quarterTurns = 0
        flipHorizontal = false
        flipVertical = false
        cropRect = .full
        optics = OpticsState()
    }
}
