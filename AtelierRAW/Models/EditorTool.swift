import Foundation

enum EditorTool: String, CaseIterable, Identifiable {
    case presets
    case adjust
    case colorPro
    case crop
    case ai
    case layers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .presets: return "Filtres"
        case .adjust: return "Réglages"
        case .colorPro: return "Couleur+"
        case .crop: return "Recadrer"
        case .ai: return "IA & 4×"
        case .layers: return "Calques"
        }
    }

    var systemImage: String {
        switch self {
        case .presets: return "camera.filters"
        case .adjust: return "slider.horizontal.3"
        case .colorPro: return "circle.grid.cross.fill"
        case .crop: return "crop.rotate"
        case .ai: return "sparkles"
        case .layers: return "square.on.square.squareshape.controlhandles"
        }
    }
}

enum AdjustmentCategory: String, CaseIterable, Identifiable {
    case light
    case color
    case detail
    case effects
    case raw

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Lumière"
        case .color: return "Couleur"
        case .detail: return "Détail"
        case .effects: return "Effets"
        case .raw: return "RAW"
        }
    }

    var systemImage: String {
        switch self {
        case .light: return "sun.max"
        case .color: return "paintpalette"
        case .detail: return "triangle.lefthalf.filled"
        case .effects: return "circle.hexagongrid"
        case .raw: return "r.square.fill"
        }
    }
}

enum ProColorTab: String, CaseIterable, Identifiable {
    case curves
    case hsl
    case grading
    case lut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .curves: return "Courbes"
        case .hsl: return "HSL"
        case .grading: return "Grading"
        case .lut: return "LUT"
        }
    }

    var systemImage: String {
        switch self {
        case .curves: return "point.topleft.down.curvedto.point.bottomright.up"
        case .hsl: return "swatchpalette"
        case .grading: return "circle.hexagongrid.fill"
        case .lut: return "cube.transparent"
        }
    }
}

enum LayerSubTool: String, CaseIterable, Identifiable {
    case draw
    case text
    case stickers
    case doubleExp
    case frame

    var id: String { rawValue }

    var title: String {
        switch self {
        case .draw: return "Dessin"
        case .text: return "Texte"
        case .stickers: return "Formes"
        case .doubleExp: return "2e Photo"
        case .frame: return "Cadre"
        }
    }

    var systemImage: String {
        switch self {
        case .draw: return "pencil.tip.crop.circle"
        case .text: return "textformat"
        case .stickers: return "star.circle"
        case .doubleExp: return "square.on.square.dashed"
        case .frame: return "rectangle.inset.filled"
        }
    }
}

enum AIToolTab: String, CaseIterable, Identifiable {
    case enhance
    case portrait
    case localMask
    case gradients
    case background
    case retouch
    case upscale

    var id: String { rawValue }

    var title: String {
        switch self {
        case .enhance: return "Auto"
        case .portrait: return "Portrait"
        case .localMask: return "Masque"
        case .gradients: return "Dégradés"
        case .background: return "Fond"
        case .retouch: return "Retouche"
        case .upscale: return "4×"
        }
    }

    var systemImage: String {
        switch self {
        case .enhance: return "wand.and.sparkles"
        case .portrait: return "face.smiling"
        case .localMask: return "person.crop.circle.badge.checkmark"
        case .gradients: return "circle.lefthalf.striped.horizontal"
        case .background: return "person.crop.rectangle.stack"
        case .retouch: return "eraser.line.dashed"
        case .upscale: return "arrow.up.left.and.arrow.down.right.circle"
        }
    }
}

enum RetouchSubMode: String, CaseIterable, Identifiable {
    case eraser
    case cloneStamp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eraser: return "Gomme IA"
        case .cloneStamp: return "Tampon"
        }
    }
}
