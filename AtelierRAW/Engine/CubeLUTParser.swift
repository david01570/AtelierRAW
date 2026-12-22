import Foundation
import CoreImage

struct ParsedCubeLUT: Equatable {
    let name: String
    let dimension: Int
    /// Packed RGBA float32 data of length dimension^3 * 4.
    let cubeData: Data
}

enum CubeLUTError: LocalizedError {
    case unreadable
    case missingDimension
    case unsupportedDimension(Int)
    case incompleteData(expected: Int, actual: Int)

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "Impossible de lire le fichier .cube."
        case .missingDimension:
            return "Le fichier .cube ne contient pas LUT_3D_SIZE."
        case .unsupportedDimension(let d):
            return "Taille de LUT 3D non prise en charge (\(d)). Utilise entre 2 et 65."
        case .incompleteData(let expected, let actual):
            return "Données .cube incomplètes (\(actual)/\(expected) triplets RGB)."
        }
    }
}

/// Parses standard Adobe / DaVinci Resolve 3D `.cube` LUT files into CoreImage CIColorCube data.
enum CubeLUTParser {
    static func parse(from url: URL) throws -> ParsedCubeLUT {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let content = try String(contentsOf: url, encoding: .utf8)
        let title = url.deletingPathExtension().lastPathComponent
        return try parse(content: content, defaultName: title)
    }

    static func parse(content: String, defaultName: String) throws -> ParsedCubeLUT {
        var dimension: Int?
        var title = defaultName
        var domainMin: (Float, Float, Float) = (0, 0, 0)
        var domainMax: (Float, Float, Float) = (1, 1, 1)
        var triplets: [(Float, Float, Float)] = []

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            let upper = first.uppercased()

            if upper == "TITLE" {
                let rest = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
                let unquoted = rest.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                if !unquoted.isEmpty { title = unquoted }
            } else if upper == "LUT_3D_SIZE", parts.count >= 2, let n = Int(parts[1]) {
                dimension = n
                triplets.reserveCapacity(n * n * n)
            } else if upper == "DOMAIN_MIN", parts.count >= 4,
                      let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                domainMin = (r, g, b)
            } else if upper == "DOMAIN_MAX", parts.count >= 4,
                      let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                domainMax = (r, g, b)
            } else if parts.count >= 3,
                      let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]) {
                triplets.append((r, g, b))
            }
        }

        guard let dim = dimension else {
            throw CubeLUTError.missingDimension
        }
        guard dim >= 2 && dim <= 65 else {
            throw CubeLUTError.unsupportedDimension(dim)
        }

        let expected = dim * dim * dim
        guard triplets.count >= expected else {
            throw CubeLUTError.incompleteData(expected: expected, actual: triplets.count)
        }

        let spanR = max(0.0001, domainMax.0 - domainMin.0)
        let spanG = max(0.0001, domainMax.1 - domainMin.1)
        let spanB = max(0.0001, domainMax.2 - domainMin.2)

        var floats = [Float](repeating: 1.0, count: expected * 4)
        for i in 0..<expected {
            let t = triplets[i]
            floats[i * 4 + 0] = max(0, min(1, (t.0 - domainMin.0) / spanR))
            floats[i * 4 + 1] = max(0, min(1, (t.1 - domainMin.1) / spanG))
            floats[i * 4 + 2] = max(0, min(1, (t.2 - domainMin.2) / spanB))
            floats[i * 4 + 3] = 1.0
        }

        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        return ParsedCubeLUT(name: title, dimension: dim, cubeData: data)
    }

    static func apply(lut: ParsedCubeLUT, to image: CIImage, intensity: Double) -> CIImage {
        let mix = max(0.0, min(1.0, intensity))
        guard mix > 0.001, let filter = CIFilter(name: "CIColorCubeWithColorSpace") else {
            return image
        }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(lut.dimension, forKey: "inputCubeDimension")
        filter.setValue(lut.cubeData, forKey: "inputCubeData")
        filter.setValue(srgb, forKey: "inputColorSpace")

        guard let output = filter.outputImage else { return image }
        if mix >= 0.999 {
            return output.cropped(to: image.extent)
        }
        let faded = output.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(mix)),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
        return faded.applyingFilter("CISourceOverCompositing", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: image.extent)
    }
}
