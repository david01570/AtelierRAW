import Foundation
import CoreGraphics
import CoreImage

/// Metadata describing the currently loaded image document.
struct ImageDocument: Equatable {
    let fileName: String
    let formatLabel: String
    let isRAW: Bool
    let isTIFF: Bool
    let pixelSize: CGSize
    let bitDepth: Int
    let colorSpaceName: String
    let cameraModel: String?
    let lensModel: String?
    let focalLength: String?
    let aperture: String?
    let shutterSpeed: String?
    let iso: String?
    let capturedDate: String?
    let fileSizeBytes: Int?
    let rawProperties: [String: Any]?

    static func == (lhs: ImageDocument, rhs: ImageDocument) -> Bool {
        lhs.fileName == rhs.fileName &&
        lhs.formatLabel == rhs.formatLabel &&
        lhs.isRAW == rhs.isRAW &&
        lhs.isTIFF == rhs.isTIFF &&
        lhs.pixelSize == rhs.pixelSize &&
        lhs.bitDepth == rhs.bitDepth &&
        lhs.colorSpaceName == rhs.colorSpaceName &&
        lhs.fileSizeBytes == rhs.fileSizeBytes
    }

    var megapixelsText: String {
        let mp = (pixelSize.width * pixelSize.height) / 1_000_000.0
        if mp >= 1.0 {
            return String(format: "%.1f MP", mp)
        }
        return "\(Int(pixelSize.width))×\(Int(pixelSize.height))"
    }

    var resolutionText: String {
        "\(Int(pixelSize.width)) × \(Int(pixelSize.height)) px"
    }

    var fileSizeText: String {
        guard let bytes = fileSizeBytes else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }

    var metadataRows: [(String, String)] {
        var rows: [(String, String)] = [
            ("Fichier", fileName),
            ("Format", formatLabel),
            ("Dimensions", resolutionText),
            ("Définition", megapixelsText),
            ("Profondeur", "\(bitDepth) bits / canal"),
            ("Espace couleur", colorSpaceName),
            ("Poids", fileSizeText)
        ]
        if let cameraModel, !cameraModel.isEmpty { rows.append(("Boîtier", cameraModel)) }
        if let lensModel, !lensModel.isEmpty { rows.append(("Objectif", lensModel)) }
        if let focalLength, !focalLength.isEmpty { rows.append(("Focale", focalLength)) }
        if let aperture, !aperture.isEmpty { rows.append(("Ouverture", aperture)) }
        if let shutterSpeed, !shutterSpeed.isEmpty { rows.append(("Vitesse", shutterSpeed)) }
        if let iso, !iso.isEmpty { rows.append(("ISO", iso)) }
        if let capturedDate, !capturedDate.isEmpty { rows.append(("Date", capturedDate)) }
        return rows
    }
}
