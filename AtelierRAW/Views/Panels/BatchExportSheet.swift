import SwiftUI
import PhotosUI
import PencilKit
import UniformTypeIdentifiers

/// Multi-photo Batch Export sheet: applies the current look (preset/color/curves/HSL/LUT/frame/Auto-UHD)
/// to up to 20 photos and exports them straight into the Photos library.
struct BatchExportSheet: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var settings = ExportSettings()
    @State private var applyAutoUHD = true
    @State private var includeFrame = true
    @State private var isRunning = false
    @State private var completedCount = 0
    @State private var totalCount = 0
    @State private var statusLine: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Sélection du lot") {
                    PhotosPicker(
                        selection: $selectedItems,
                        maxSelectionCount: 20,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        HStack {
                            Image(systemName: "photo.stack.fill")
                                .foregroundColor(Theme.accent)
                            Text(selectedItems.isEmpty ? "Choisir jusqu'à 20 photos…" : "\(selectedItems.count) photo(s) sélectionnée(s)")
                                .foregroundColor(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(Theme.textMuted)
                        }
                    }
                    .listRowBackground(Theme.surface)
                }

                Section("Traitement appliqué à tout le lot") {
                    Toggle("Appliquer Mode Auto Ultra-HD", isOn: $applyAutoUHD)
                        .tint(Theme.aiPurple)
                        .listRowBackground(Theme.surface)

                    Toggle("Inclure cadre / filigrane actuel", isOn: $includeFrame)
                        .tint(Theme.accent)
                        .listRowBackground(Theme.surface)

                    Picker("Format", selection: $settings.format) {
                        ForEach(ExportFormat.allCases) { fmt in
                            Text(fmt.rawValue).tag(fmt)
                        }
                    }
                    .listRowBackground(Theme.surface)

                    if settings.format.supportsQuality {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Qualité")
                                Spacer()
                                Text("\(Int(round(settings.quality * 100))) %")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(Theme.accent)
                            }
                            Slider(value: $settings.quality, in: 0.3...1.0, step: 0.05)
                                .tint(Theme.accent)
                        }
                        .listRowBackground(Theme.surface)
                    }

                    Picker("Taille max", selection: $settings.maxLongEdge) {
                        Text("Native / Upscalée").tag(0)
                        Text("4096 px (4K)").tag(4096)
                        Text("2048 px (HD)").tag(2048)
                    }
                    .listRowBackground(Theme.surface)
                }

                if isRunning || statusLine != nil {
                    Section("Progression") {
                        if isRunning && totalCount > 0 {
                            ProgressView(value: Double(completedCount), total: Double(totalCount))
                                .tint(Theme.success)
                                .listRowBackground(Theme.surface)
                        }
                        if let statusLine {
                            Text(statusLine)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(isRunning ? Theme.accent : Theme.success)
                                .listRowBackground(Theme.surface)
                        }
                    }
                }

                Section {
                    Button {
                        runBatch()
                    } label: {
                        HStack {
                            Spacer()
                            if isRunning {
                                ProgressView().tint(.white).padding(.trailing, 8)
                            } else {
                                Image(systemName: "bolt.circle.fill")
                            }
                            Text(isRunning ? "Traitement en cours…" : "Exporter le lot vers Photos")
                                .font(.system(size: 15, weight: .bold))
                            Spacer()
                        }
                        .foregroundColor(.white)
                    }
                    .disabled(selectedItems.isEmpty || isRunning)
                    .listRowBackground(selectedItems.isEmpty ? Theme.surfaceElevated : Theme.accent)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Export par lot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func runBatch() {
        guard !selectedItems.isEmpty else { return }
        isRunning = true
        completedCount = 0
        totalCount = selectedItems.count
        statusLine = "Préparation du lot…"

        let baseLook = PresetStore.sanitizedLook(from: viewModel.editState)
        let frameCopy = viewModel.editState.frameSettings
        let activeLUT = viewModel.activeLUT
        let proc = viewModel.processor
        let items = selectedItems
        let exportSettings = settings
        let useUHD = applyAutoUHD
        let useFrame = includeFrame

        Task {
            var successCount = 0
            for (index, item) in items.enumerated() {
                statusLine = "Traitement \(index + 1) / \(items.count)…"
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let typeHint = item.supportedContentTypes.first?.identifier
                    let loaded = try await Task.detached(priority: .userInitiated) {
                        try RawLoader.load(data: data, fileName: "Lot_\(index + 1).\(ext)", fileExtension: ext, typeHint: typeHint)
                    }.value

                    var state = baseLook
                    if useFrame {
                        state.frameSettings = frameCopy
                    }
                    if useUHD {
                        state = await Task.detached(priority: .userInitiated) {
                            OptimalUHDEngine.computeOptimalState(for: loaded.baseCIImage, current: state, intensity: 0.78)
                        }.value
                    }

                    let file = try await Task.detached(priority: .userInitiated) {
                        try ExportEngine.export(
                            asset: loaded,
                            state: state,
                            foregroundMask: nil,
                            activeLUT: activeLUT,
                            doubleExposureImage: nil,
                            drawing: PKDrawing(),
                            drawingCanvasSize: .zero,
                            settings: exportSettings,
                            processor: proc
                        )
                    }.value

                    try await viewModel.saveFileToPhotos(file)
                    successCount += 1
                } catch {
                    // Continue batch even if one item fails
                }
                completedCount = index + 1
            }

            isRunning = false
            statusLine = "Terminé : \(successCount) / \(items.count) photo(s) enregistrées dans Photos !"
            viewModel.showToast("\(successCount) photo(s) exportées")
        }
    }
}
