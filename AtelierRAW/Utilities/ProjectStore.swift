import Foundation
import UIKit

struct SavedProjectEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    let formatLabel: String
    let updatedAt: Date
    let imageFileName: String
    let thumbnailFileName: String
    var editState: EditState
    let isRAW: Bool
}

/// Persists recent non-destructive editing projects (source bytes + EditState JSON + thumbnail) locally.
enum ProjectStore {
    private static let maxProjects = 12

    private static var rootDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("AtelierRAW/Projects", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var indexURL: URL {
        rootDir.appendingPathComponent("index.json")
    }

    static func loadIndex() -> [SavedProjectEntry] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let items = (try? JSONDecoder().decode([SavedProjectEntry].self, from: data)) ?? []
        return items.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func saveProject(
        id: UUID? = nil,
        name: String,
        sourceData: Data,
        fileExtension: String,
        formatLabel: String,
        isRAW: Bool,
        thumbnail: UIImage?,
        editState: EditState
    ) -> SavedProjectEntry? {
        let projectID = id ?? UUID()
        let ext = fileExtension.isEmpty ? "jpg" : fileExtension.lowercased()
        let imageFileName = "\(projectID.uuidString).\(ext)"
        let thumbFileName = "\(projectID.uuidString)_thumb.jpg"

        let imageURL = rootDir.appendingPathComponent(imageFileName)
        let thumbURL = rootDir.appendingPathComponent(thumbFileName)

        do {
            try sourceData.write(to: imageURL, options: .atomic)
            if let thumb = thumbnail, let jpg = resizedThumbnail(thumb, maxSide: 280).jpegData(compressionQuality: 0.78) {
                try jpg.write(to: thumbURL, options: .atomic)
            }
        } catch {
            return nil
        }

        let entry = SavedProjectEntry(
            id: projectID,
            name: name,
            formatLabel: formatLabel,
            updatedAt: Date(),
            imageFileName: imageFileName,
            thumbnailFileName: thumbFileName,
            editState: editState,
            isRAW: isRAW
        )

        var list = loadIndex().filter { $0.id != projectID }
        list.insert(entry, at: 0)

        // Prune oldest beyond maxProjects
        if list.count > maxProjects {
            for dropped in list.suffix(from: maxProjects) {
                try? FileManager.default.removeItem(at: rootDir.appendingPathComponent(dropped.imageFileName))
                try? FileManager.default.removeItem(at: rootDir.appendingPathComponent(dropped.thumbnailFileName))
            }
            list = Array(list.prefix(maxProjects))
        }

        if let encoded = try? JSONEncoder().encode(list) {
            try? encoded.write(to: indexURL, options: .atomic)
        }
        return entry
    }

    static func imageURL(for entry: SavedProjectEntry) -> URL {
        rootDir.appendingPathComponent(entry.imageFileName)
    }

    static func loadThumbnail(for entry: SavedProjectEntry) -> UIImage? {
        let url = rootDir.appendingPathComponent(entry.thumbnailFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func deleteProject(_ id: UUID) {
        var list = loadIndex()
        if let target = list.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: rootDir.appendingPathComponent(target.imageFileName))
            try? FileManager.default.removeItem(at: rootDir.appendingPathComponent(target.thumbnailFileName))
        }
        list.removeAll { $0.id == id }
        if let encoded = try? JSONEncoder().encode(list) {
            try? encoded.write(to: indexURL, options: .atomic)
        }
    }

    /// Saves a copied `.cube` LUT file locally so projects and presets can reload it anytime.
    static func storeLUT(from url: URL) throws -> ActiveLUTReference {
        let lutDir = rootDir.deletingLastPathComponent().appendingPathComponent("LUTs", isDirectory: true)
        try FileManager.default.createDirectory(at: lutDir, withIntermediateDirectories: true)
        let safeName = "\(UUID().uuidString)_\(url.lastPathComponent)"
        let dst = lutDir.appendingPathComponent(safeName)
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        try data.write(to: dst, options: .atomic)
        let display = url.deletingPathExtension().lastPathComponent
        return ActiveLUTReference(fileName: safeName, displayName: display, intensity: 1.0)
    }

    static func lutURL(for ref: ActiveLUTReference) -> URL {
        rootDir.deletingLastPathComponent().appendingPathComponent("LUTs/\(ref.fileName)")
    }

    private static func resizedThumbnail(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let newSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
