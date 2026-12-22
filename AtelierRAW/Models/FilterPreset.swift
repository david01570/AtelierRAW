import Foundation

struct FilterPreset: Identifiable, Equatable {
    static let noneID = "none"

    let id: String
    let name: String
    let category: String
    let ciFilterName: String?
    let exposureOffset: Double
    let contrastOffset: Double
    let saturationOffset: Double
    let vibranceOffset: Double
    let temperatureOffset: Double
    let fadeOffset: Double
    let vignetteOffset: Double
    let grainOffset: Double
    let forceBW: Bool

    init(
        id: String,
        name: String,
        category: String,
        ciFilterName: String? = nil,
        exposureOffset: Double = 0,
        contrastOffset: Double = 0,
        saturationOffset: Double = 0,
        vibranceOffset: Double = 0,
        temperatureOffset: Double = 0,
        fadeOffset: Double = 0,
        vignetteOffset: Double = 0,
        grainOffset: Double = 0,
        forceBW: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.ciFilterName = ciFilterName
        self.exposureOffset = exposureOffset
        self.contrastOffset = contrastOffset
        self.saturationOffset = saturationOffset
        self.vibranceOffset = vibranceOffset
        self.temperatureOffset = temperatureOffset
        self.fadeOffset = fadeOffset
        self.vignetteOffset = vignetteOffset
        self.grainOffset = grainOffset
        self.forceBW = forceBW
    }

    static let all: [FilterPreset] = [
        FilterPreset(id: noneID, name: "Original", category: "Base"),
        FilterPreset(
            id: "cine_teal",
            name: "Cinéma",
            category: "Film",
            ciFilterName: "CIPhotoEffectProcess",
            exposureOffset: 0.05,
            contrastOffset: 0.16,
            saturationOffset: -0.06,
            temperatureOffset: -10,
            vignetteOffset: 0.25
        ),
        FilterPreset(
            id: "kodak_warm",
            name: "Argentique",
            category: "Film",
            ciFilterName: "CIPhotoEffectTransfer",
            exposureOffset: 0.1,
            contrastOffset: 0.08,
            temperatureOffset: 16,
            fadeOffset: 0.14,
            grainOffset: 0.22
        ),
        FilterPreset(
            id: "chrome",
            name: "Chrome",
            category: "Couleur",
            ciFilterName: "CIPhotoEffectChrome",
            contrastOffset: 0.12,
            vibranceOffset: 0.25
        ),
        FilterPreset(
            id: "matte_pro",
            name: "Mat Pro",
            category: "Studio",
            ciFilterName: "CIPhotoEffectFade",
            contrastOffset: -0.08,
            saturationOffset: -0.15,
            fadeOffset: 0.28,
            vignetteOffset: 0.18
        ),
        FilterPreset(
            id: "portrait_soft",
            name: "Portrait",
            category: "Portrait",
            exposureOffset: 0.15,
            contrastOffset: -0.05,
            vibranceOffset: 0.18,
            temperatureOffset: 8,
            fadeOffset: 0.08
        ),
        FilterPreset(
            id: "landscape_pop",
            name: "Paysage",
            category: "Nature",
            contrastOffset: 0.18,
            saturationOffset: 0.12,
            vibranceOffset: 0.35,
            vignetteOffset: 0.12
        ),
        FilterPreset(
            id: "noir_pro",
            name: "Noir Pro",
            category: "N&B",
            ciFilterName: "CIPhotoEffectNoir",
            contrastOffset: 0.22,
            vignetteOffset: 0.28,
            grainOffset: 0.18,
            forceBW: true
        ),
        FilterPreset(
            id: "mono_silver",
            name: "Argenté",
            category: "N&B",
            ciFilterName: "CIPhotoEffectMono",
            exposureOffset: 0.05,
            contrastOffset: 0.10,
            fadeOffset: 0.12,
            forceBW: true
        ),
        FilterPreset(
            id: "tonal_bw",
            name: "Tonal N&B",
            category: "N&B",
            ciFilterName: "CIPhotoEffectTonal",
            contrastOffset: 0.12,
            forceBW: true
        ),
        FilterPreset(
            id: "instant_retro",
            name: "Instant",
            category: "Vintage",
            ciFilterName: "CIPhotoEffectInstant",
            fadeOffset: 0.22,
            temperatureOffset: 10,
            vignetteOffset: 0.22,
            grainOffset: 0.25
        ),
        FilterPreset(
            id: "night_blue",
            name: "Nuit",
            category: "Ambiance",
            exposureOffset: -0.15,
            contrastOffset: 0.24,
            saturationOffset: -0.08,
            temperatureOffset: -26,
            vignetteOffset: 0.35
        )
    ]

    static func preset(for id: String) -> FilterPreset {
        all.first { $0.id == id } ?? all[0]
    }
}
