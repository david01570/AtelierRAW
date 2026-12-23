import Foundation

struct CustomPreset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var createdAt: Date
    var state: EditState

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), state: EditState) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.state = state
    }
}

/// Persists user-created presets locally as JSON inside Application Support/AtelierRAW.
enum PresetStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("AtelierRAW", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("custom_presets.json")
    }

    static func load() -> [CustomPreset] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([CustomPreset].self, from: data)) ?? []
    }

    static func save(_ presets: [CustomPreset]) {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Strips geometry, overlays, strokes, and frame so a custom preset transfers only the color look.
    static func sanitizedLook(from source: EditState) -> EditState {
        var look = EditState()
        look.exposure = source.exposure
        look.contrast = source.contrast
        look.highlights = source.highlights
        look.shadows = source.shadows
        look.whites = source.whites
        look.blacks = source.blacks
        look.brightness = source.brightness
        look.gamma = source.gamma
        look.temperature = source.temperature
        look.tint = source.tint
        look.vibrance = source.vibrance
        look.saturation = source.saturation
        look.hue = source.hue
        look.blackAndWhite = source.blackAndWhite
        look.toneCurves = source.toneCurves
        look.hslMixer = source.hslMixer
        look.colorGrading = source.colorGrading
        look.activeLUT = source.activeLUT
        look.sharpness = source.sharpness
        look.clarity = source.clarity
        look.dehaze = source.dehaze
        look.noiseReduction = source.noiseReduction
        look.vignette = source.vignette
        look.movableVignette = source.movableVignette
        look.grain = source.grain
        look.fade = source.fade
        look.bloom = source.bloom
        look.creativeStudio.halation = source.creativeStudio.halation
        look.selectedPresetID = source.selectedPresetID
        look.presetIntensity = source.presetIntensity
        look.filmStock = source.filmStock
        look.filmStockIntensity = source.filmStockIntensity
        return look
    }
}
