import Foundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import UIKit

/// Result returned when loading a photo (RAW, TIFF, PNG, JPEG, HEIC, WebP).
struct LoadedImageAsset {
    let baseCIImage: CIImage
    let rawFilter: CIRAWFilter?
    let document: ImageDocument
    let sourceMetadata: [String: Any]
    let sourceURL: URL?
    let sourceData: Data?
}

enum RawLoaderError: LocalizedError {
    case unreadableImage
    case unsupportedData

    var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "Impossible de lire ce fichier image."
        case .unsupportedData:
            return "Format d'image non pris en charge par iOS."
        }
    }
}

/// Loads camera RAW (DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2), 8/16-bit TIFF, HEIC, PNG, JPEG, and WebP.
enum RawLoader {
    private static let rawExtensions: Set<String> = [
        "dng", "cr2", "cr3", "nef", "nrw", "arw", "srf", "sr2",
        "raf", "orf", "rw2", "pef", "srw", "raw", "iiq", "3fr"
    ]

    static func load(from url: URL) throws -> LoadedImageAsset {
        let data = try Data(contentsOf: url)
        let ext = url.pathExtension.lowercased()
        let utType = UTType(filenameExtension: ext)
        return try load(
            data: data,
            fileName: url.lastPathComponent,
            fileExtension: ext,
            typeHint: utType?.identifier,
            sourceURL: url
        )
    }

    static func load(
        data: Data,
        fileName: String,
        fileExtension: String? = nil,
        typeHint: String? = nil,
        sourceURL: URL? = nil
    ) throws -> LoadedImageAsset {
        let ext = (fileExtension ?? URL(fileURLWithPath: fileName).pathExtension).lowercased()
        let source = CGImageSourceCreateWithData(data as CFData, nil)
        let sourceTypeID = source.flatMap { CGImageSourceGetType($0) as String? } ?? typeHint
        let properties = (source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] }) ?? [:]

        let isRAWType: Bool = {
            if rawExtensions.contains(ext) { return true }
            if let sourceTypeID, let ut = UTType(sourceTypeID) {
                if ut.conforms(to: .rawImage) { return true }
            }
            if let typeHint, let ut = UTType(typeHint) {
                if ut.conforms(to: .rawImage) { return true }
            }
            return false
        }()

        let isTIFFType: Bool = {
            if ext == "tif" || ext == "tiff" { return true }
            if let sourceTypeID, let ut = UTType(sourceTypeID), ut.conforms(to: .tiff) { return true }
            return false
        }()

        var rawFilter: CIRAWFilter?
        var ciImage: CIImage?

        // 1. Try CIRAWFilter first for RAW / DNG camera files
        if isRAWType {
            if let url = sourceURL, let filter = CIRAWFilter(imageURL: url) {
                rawFilter = filter
            } else if let filter = CIRAWFilter(imageData: data, identifierHint: sourceTypeID) {
                rawFilter = filter
            }
            if let filter = rawFilter {
                filter.isDraftModeEnabled = false
                ciImage = filter.outputImage
            }
        }

        // 2. Fallback to high-precision CIImage decode (preserves 16-bit TIFF, Display P3, orientation)
        if ciImage == nil {
            let options: [CIImageOption: Any] = [
                .applyOrientationProperty: true
            ]
            ciImage = CIImage(data: data, options: options)
        }

        // 3. Final fallback via UIImage
        if ciImage == nil, let uiImage = UIImage(data: data), let cg = uiImage.cgImage {
            ciImage = CIImage(cgImage: cg)
        }

        guard let finalImage = ciImage else {
            throw RawLoaderError.unreadableImage
        }

        let orientedSize = finalImage.extent.size
        let formatLabel = resolveFormatLabel(ext: ext, sourceTypeID: sourceTypeID, isRAW: rawFilter != nil, isTIFF: isTIFFType)
        let bitDepth = (properties[kCGImagePropertyDepth as String] as? Int) ?? (rawFilter != nil ? 16 : 8)
        let colorModel = (properties[kCGImagePropertyColorModel as String] as? String) ?? "RGB"
        let profileName = (properties[kCGImagePropertyProfileName as String] as? String) ?? (rawFilter != nil ? "RAW Linéaire / Display P3" : colorModel)

        let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]

        let cameraMake = tiff?[kCGImagePropertyTIFFMake as String] as? String
        let cameraModelRaw = tiff?[kCGImagePropertyTIFFModel as String] as? String
        let cameraModel: String? = {
            if let m = cameraModelRaw, let mk = cameraMake, !m.lowercased().contains(mk.lowercased()) {
                return "\(mk) \(m)"
            }
            return cameraModelRaw ?? cameraMake
        }()

        let lensModel = exif?[kCGImagePropertyExifLensModel as String] as? String
        let focalLength: String? = (exif?[kCGImagePropertyExifFocalLength as String] as? Double).map {
            String(format: "%.0f mm", $0)
        }
        let aperture: String? = (exif?[kCGImagePropertyExifFNumber as String] as? Double).map {
            String(format: "f/%.1f", $0)
        }
        let shutterSpeed: String? = (exif?[kCGImagePropertyExifExposureTime as String] as? Double).map { t in
            if t >= 1.0 { return String(format: "%.1f s", t) }
            guard t > 0 else { return "—" }
            return "1/\(Int(round(1.0 / t))) s"
        }
        let iso: String? = (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [Int])?.first.map { "ISO \($0)" }
        let capturedDate = exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String

        let document = ImageDocument(
            fileName: fileName,
            formatLabel: formatLabel,
            isRAW: rawFilter != nil,
            isTIFF: isTIFFType,
            pixelSize: orientedSize,
            bitDepth: bitDepth,
            colorSpaceName: profileName,
            cameraModel: cameraModel,
            lensModel: lensModel,
            focalLength: focalLength,
            aperture: aperture,
            shutterSpeed: shutterSpeed,
            iso: iso,
            capturedDate: capturedDate,
            fileSizeBytes: data.count,
            rawProperties: rawFilter?.properties as? [String: Any]
        )

        return LoadedImageAsset(
            baseCIImage: finalImage,
            rawFilter: rawFilter,
            document: document,
            sourceMetadata: properties,
            sourceURL: sourceURL,
            sourceData: data
        )
    }

    static func makeFromUIImage(_ uiImage: UIImage, name: String) -> LoadedImageAsset {
        let ciImage = CIImage(image: uiImage) ?? CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 1200, height: 900))
        let doc = ImageDocument(
            fileName: name,
            formatLabel: "PNG (Démo)",
            isRAW: false,
            isTIFF: false,
            pixelSize: ciImage.extent.size,
            bitDepth: 8,
            colorSpaceName: "Display P3",
            cameraModel: "AtelierRAW Studio",
            lensModel: "Synthétique 24mm f/1.8",
            focalLength: "24 mm",
            aperture: "f/1.8",
            shutterSpeed: "1/250 s",
            iso: "ISO 100",
            capturedDate: nil,
            fileSizeBytes: nil,
            rawProperties: nil
        )
        return LoadedImageAsset(
            baseCIImage: ciImage,
            rawFilter: nil,
            document: doc,
            sourceMetadata: [:],
            sourceURL: nil,
            sourceData: nil
        )
    }

    private static func resolveFormatLabel(ext: String, sourceTypeID: String?, isRAW: Bool, isTIFF: Bool) -> String {
        if isRAW {
            return ext.isEmpty ? "RAW" : "RAW (\(ext.uppercased()))"
        }
        if isTIFF { return "TIFF" }
        if !ext.isEmpty { return ext.uppercased() }
        if let sourceTypeID {
            if sourceTypeID.contains("webp") { return "WebP" }
            if sourceTypeID.contains("heic") || sourceTypeID.contains("heif") { return "HEIC" }
            if sourceTypeID.contains("png") { return "PNG" }
            if sourceTypeID.contains("jpeg") { return "JPEG" }
        }
        return "IMAGE"
    }
}
