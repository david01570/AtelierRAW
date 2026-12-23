import Foundation
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import UIKit
import PencilKit

#if canImport(libwebp)
import libwebp
#endif

enum ExportError: LocalizedError {
    case encodingFailed(String)
    case webpUnavailable

    var errorDescription: String? {
        switch self {
        case .encodingFailed(let reason):
            return "Échec de l'export : \(reason)"
        case .webpUnavailable:
            return "L'encodeur libwebp n'est pas lié dans ce build. Utilise PNG/TIFF/HEIC ou compile via GitHub Actions."
        }
    }
}

struct ExportedFile {
    let data: Data
    let fileURL: URL
    let fileName: String
    let pixelSize: CGSize
    let format: ExportFormat
}

/// High-precision exporter supporting JPEG, PNG (8/16-bit), TIFF (16-bit LZW / uncompressed lossless), HEIC, and WebP (via libwebp).
enum ExportEngine {
    static func export(
        asset: LoadedImageAsset,
        state: EditState,
        foregroundMask: CIImage?,
        detectedFaces: [CGRect] = [],
        activeLUT: ParsedCubeLUT? = nil,
        doubleExposureImage: CIImage? = nil,
        drawing: PKDrawing,
        drawingCanvasSize: CGSize,
        settings: ExportSettings,
        processor: ImageProcessor
    ) throws -> ExportedFile {
        // 1. Render full-resolution CoreImage pipeline (including RAW develop + Portrait + Film + AI + Pro Color + LUT + UHD + upscale)
        var ciImage = processor.buildPipelineImage(
            asset: asset,
            state: state,
            foregroundMask: foregroundMask,
            detectedFaces: detectedFaces,
            activeLUT: activeLUT,
            doubleExposureImage: doubleExposureImage,
            isPreview: false
        )

        // 2. Optional resize if user selected a max long edge
        if settings.maxLongEdge > 0 {
            let maxSide = max(ciImage.extent.width, ciImage.extent.height)
            let targetMax = CGFloat(settings.maxLongEdge)
            if maxSide > targetMax {
                let scale = targetMax / maxSide
                ciImage = ciImage.applyingFilter("CILanczosScaleTransform", parameters: [
                    kCIInputScaleKey: scale,
                    kCIInputAspectRatioKey: 1.0
                ])
                ciImage = ciImage.transformed(by: CGAffineTransform(translationX: -ciImage.extent.origin.x, y: -ciImage.extent.origin.y))
            }
        }

        let targetColorSpace: CGColorSpace = {
            switch settings.colorSpace {
            case .displayP3:
                return CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
            case .sRGB:
                return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            }
        }()

        let extent = ciImage.extent.integral
        let hasOverlays = (!drawing.strokes.isEmpty && drawingCanvasSize.width > 1) || !state.overlayItems.isEmpty
        let hasFrame = state.frameSettings.isActive
        let hasPalette = settings.includePaletteBanner || state.showPaletteBanner
        let metadata = settings.preserveMetadata
            ? sanitizedMetadata(from: asset.sourceMetadata, policy: settings.metadataPolicy)
            : sanitizedMetadata(from: [:], policy: settings.metadataPolicy)

        let outputData: Data
        let finalPixelSize: CGSize

        if settings.format.supports16Bit && settings.bitDepth16 && !hasOverlays && !hasFrame && !hasPalette {
            // Pure 16-bit lossless export straight from CoreImage's float working buffer
            guard let cg16 = processor.context.createCGImage(
                ciImage,
                from: extent,
                format: .RGBA16,
                colorSpace: targetColorSpace
            ) else {
                throw ExportError.encodingFailed("Rendu 16 bits impossible.")
            }
            outputData = try encodeCGImage(cg16, settings: settings, metadata: metadata)
            finalPixelSize = CGSize(width: cg16.width, height: cg16.height)
        } else {
            guard var baseUI = processor.renderUIImage(from: ciImage, colorSpace: targetColorSpace, scale: 1.0) else {
                throw ExportError.encodingFailed("Rendu final impossible.")
            }

            if hasOverlays {
                baseUI = processor.compositeOverlays(
                    baseImage: baseUI,
                    drawing: drawing,
                    drawingCanvasSize: drawingCanvasSize,
                    overlays: state.overlayItems
                )
            }

            if hasPalette {
                let swatches = ColorPaletteEngine.extractPalette(from: baseUI, count: 5)
                baseUI = ColorPaletteEngine.applyPaletteBanner(to: baseUI, swatches: swatches)
            }

            if hasFrame {
                baseUI = RetouchEngine.applyFrame(to: baseUI, settings: state.frameSettings, document: asset.document)
            }

            guard let cgImage = baseUI.cgImage else {
                throw ExportError.encodingFailed("Conversion CGImage impossible.")
            }

            outputData = try encodeCGImage(cgImage, settings: settings, metadata: metadata)
            finalPixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        }

        // Write to temporary file for Sharing / Files / Photos
        let baseName = (asset.document.fileName as NSString).deletingPathExtension
        let safeBase = baseName.isEmpty ? "AtelierRAW" : baseName
        let suffix = state.upscaleFactor != .none ? "_\(state.upscaleFactor.rawValue)x" : "_edit"
        let outFileName = "\(safeBase)\(suffix).\(settings.format.fileExtension)"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(outFileName)
        try outputData.write(to: tempURL, options: .atomic)

        return ExportedFile(
            data: outputData,
            fileURL: tempURL,
            fileName: outFileName,
            pixelSize: finalPixelSize,
            format: settings.format
        )
    }

    private static func encodeCGImage(
        _ cgImage: CGImage,
        settings: ExportSettings,
        metadata: [String: Any]
    ) throws -> Data {
        if settings.format == .webp {
            return try encodeWebP(cgImage, quality: settings.quality, lossless: settings.losslessWebP)
        }

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            settings.format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw ExportError.encodingFailed("Format \(settings.format.rawValue) non disponible.")
        }

        var options = metadata
        switch settings.format {
        case .jpeg, .heic:
            options[kCGImageDestinationLossyCompressionQuality as String] = max(0.1, min(1.0, settings.quality))
        case .tiff:
            var tiffDict = (options[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
            tiffDict[kCGImagePropertyTIFFCompression as String] = settings.tiffCompression.tiffValue
            options[kCGImagePropertyTIFFDictionary as String] = tiffDict
        case .png, .webp:
            break
        }

        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ExportError.encodingFailed("Finalisation de l'encodage échouée.")
        }

        return mutableData as Data
    }

    private static func encodeWebP(_ cgImage: CGImage, quality: Double, lossless: Bool) throws -> Data {
        // Prefer system WebP writer if a future iOS version adds one
        let supportedTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        if supportedTypes.contains(UTType.webP.identifier) {
            let mutableData = NSMutableData()
            if let dest = CGImageDestinationCreateWithData(mutableData, UTType.webP.identifier as CFString, 1, nil) {
                let opts: [String: Any] = lossless
                    ? [:]
                    : [kCGImageDestinationLossyCompressionQuality as String: quality]
                CGImageDestinationAddImage(dest, cgImage, opts as CFDictionary)
                if CGImageDestinationFinalize(dest) {
                    return mutableData as Data
                }
            }
        }

        #if canImport(libwebp)
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerPixel = 4
        let stride = width * bytesPerPixel
        var rgba = [UInt8](repeating: 0, count: height * stride)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let rendered: Bool = rgba.withUnsafeMutableBytes { rawBuffer in
            guard let ptr = rawBuffer.baseAddress,
                  let ctx = CGContext(
                    data: ptr,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: stride,
                    space: colorSpace,
                    bitmapInfo: bitmapInfo
                  ) else {
                return false
            }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard rendered else {
            throw ExportError.encodingFailed("Préparation des pixels RGBA pour WebP impossible.")
        }

        var outputPtr: UnsafeMutablePointer<UInt8>?
        let encodedSize: Int = rgba.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return 0 }
            if lossless {
                return WebPEncodeLosslessRGBA(base, Int32(width), Int32(height), Int32(stride), &outputPtr)
            } else {
                let q = Float(max(1, min(100, quality * 100.0)))
                return WebPEncodeRGBA(base, Int32(width), Int32(height), Int32(stride), q, &outputPtr)
            }
        }

        guard encodedSize > 0, let out = outputPtr else {
            throw ExportError.encodingFailed("libwebp a retourné 0 octet.")
        }
        defer { WebPFree(out) }
        return Data(bytes: out, count: encodedSize)
        #else
        throw ExportError.webpUnavailable
        #endif
    }

    private static func sanitizedMetadata(from source: [String: Any], policy: MetadataExportPolicy) -> [String: Any] {
        var copy = source
        copy.removeValue(forKey: kCGImagePropertyOrientation as String)

        if policy.stripGPS {
            copy.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        }

        if policy.stripDeviceDetails {
            copy.removeValue(forKey: kCGImagePropertyExifAuxDictionary as String)
            copy.removeValue(forKey: kCGImagePropertyMakerAppleDictionary as String)
            copy.removeValue(forKey: kCGImagePropertyMakerNikonDictionary as String)
            copy.removeValue(forKey: kCGImagePropertyMakerCanonDictionary as String)
            copy.removeValue(forKey: kCGImagePropertyMakerFujiDictionary as String)
            if var tiff = copy[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
                tiff.removeValue(forKey: kCGImagePropertyTIFFMake as String)
                tiff.removeValue(forKey: kCGImagePropertyTIFFModel as String)
                tiff.removeValue(forKey: kCGImagePropertyTIFFSoftware as String)
                copy[kCGImagePropertyTIFFDictionary as String] = tiff
            }
        }

        var tiff = (copy[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
        tiff.removeValue(forKey: kCGImagePropertyTIFFOrientation as String)
        let author = policy.author.trimmingCharacters(in: .whitespacesAndNewlines)
        let copyright = policy.copyright.trimmingCharacters(in: .whitespacesAndNewlines)
        let caption = policy.caption.trimmingCharacters(in: .whitespacesAndNewlines)
        if !author.isEmpty { tiff[kCGImagePropertyTIFFArtist as String] = author }
        if !copyright.isEmpty { tiff[kCGImagePropertyTIFFCopyright as String] = copyright }
        if !caption.isEmpty { tiff[kCGImagePropertyTIFFImageDescription as String] = caption }
        if !tiff.isEmpty {
            copy[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        return copy
    }
}
