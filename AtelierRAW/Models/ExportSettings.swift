import Foundation
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpeg = "JPEG"
    case png = "PNG"
    case tiff = "TIFF"
    case webp = "WebP"
    case heic = "HEIC"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .tiff: return "tiff"
        case .webp: return "webp"
        case .heic: return "heic"
        }
    }

    var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .tiff: return .tiff
        case .webp: return .webP
        case .heic: return .heic
        }
    }

    var supportsQuality: Bool {
        switch self {
        case .jpeg, .heic: return true
        case .webp: return true
        case .png, .tiff: return false
        }
    }

    var supports16Bit: Bool {
        switch self {
        case .png, .tiff: return true
        default: return false
        }
    }

    var supportsAlpha: Bool {
        switch self {
        case .png, .tiff, .webp, .heic: return true
        case .jpeg: return false
        }
    }

    var summary: String {
        switch self {
        case .jpeg: return "Universel · compact"
        case .png: return "Sans perte · transparence"
        case .tiff: return "Archive pro · 16 bits sans perte"
        case .webp: return "Web moderne · libwebp"
        case .heic: return "Apple haute efficacité"
        }
    }
}

enum ExportColorSpace: String, CaseIterable, Identifiable {
    case displayP3 = "Display P3"
    case sRGB = "sRGB"

    var id: String { rawValue }
}

enum TIFFCompression: String, CaseIterable, Identifiable {
    case lzw = "LZW (sans perte)"
    case none = "Non compressé"

    var id: String { rawValue }

    var tiffValue: Int {
        switch self {
        case .none: return 1
        case .lzw: return 5
        }
    }
}

struct ExportSettings: Equatable {
    var format: ExportFormat = .jpeg
    var quality: Double = 0.92          // 0.1 ... 1.0
    var losslessWebP: Bool = false
    var bitDepth16: Bool = true         // Used for TIFF / PNG
    var tiffCompression: TIFFCompression = .lzw
    var colorSpace: ExportColorSpace = .displayP3
    var preserveMetadata: Bool = true
    var metadataPolicy: MetadataExportPolicy = MetadataExportPolicy()
    var includePaletteBanner: Bool = false
    var maxLongEdge: Int = 0            // 0 = native/upscaled full resolution
}
