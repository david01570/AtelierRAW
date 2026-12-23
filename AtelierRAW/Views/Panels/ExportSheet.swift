import SwiftUI
import UIKit

struct ExportSheet: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var settings = ExportSettings()
    @State private var isExporting = false
    @State private var statusMessage: String?
    @State private var shareURL: URL?
    @State private var showShareSheet = false
    @State private var lastExportInfo: String?

    private let resizePresets: [(label: String, pixels: Int)] = [
        ("Native / Upscalée", 0),
        ("4096 px (4K)", 4096),
        ("2048 px (Web HD)", 2048),
        ("1200 px (Réseaux)", 1200)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Format d'export") {
                    ForEach(ExportFormat.allCases) { format in
                        let isSelected = settings.format == format
                        Button {
                            settings.format = format
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(format.rawValue)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(isSelected ? Theme.accent : Theme.textPrimary)
                                    Text(format.summary)
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textSecondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(Theme.accent)
                                }
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }
                }

                Section("Paramètres") {
                    if settings.format == .webp {
                        Toggle("WebP sans perte (Lossless)", isOn: $settings.losslessWebP)
                            .tint(Theme.accent)
                            .listRowBackground(Theme.surface)
                    }

                    if settings.format.supportsQuality && !(settings.format == .webp && settings.losslessWebP) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Qualité")
                                Spacer()
                                Text("\(Int(round(settings.quality * 100))) %")
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundColor(Theme.accent)
                            }
                            Slider(value: $settings.quality, in: 0.2...1.0, step: 0.02)
                                .tint(Theme.accent)
                        }
                        .listRowBackground(Theme.surface)
                    }

                    if settings.format.supports16Bit {
                        Toggle("Profondeur 16 bits sans perte", isOn: $settings.bitDepth16)
                            .tint(Theme.rawAmber)
                            .listRowBackground(Theme.surface)
                    }

                    if settings.format == .tiff {
                        Picker("Compression TIFF", selection: $settings.tiffCompression) {
                            ForEach(TIFFCompression.allCases) { comp in
                                Text(comp.rawValue).tag(comp)
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }

                    Picker("Espace colorimétrique", selection: $settings.colorSpace) {
                        ForEach(ExportColorSpace.allCases) { cs in
                            Text(cs.rawValue).tag(cs)
                        }
                    }
                    .listRowBackground(Theme.surface)

                    Picker("Redimensionnement", selection: $settings.maxLongEdge) {
                        ForEach(resizePresets, id: \.pixels) { item in
                            Text(item.label).tag(item.pixels)
                        }
                    }
                    .listRowBackground(Theme.surface)

                    Toggle("Conserver métadonnées EXIF", isOn: $settings.preserveMetadata)
                        .tint(Theme.accent)
                        .listRowBackground(Theme.surface)

                    Toggle("Ajouter bandeau Palette (5 couleurs)", isOn: $settings.includePaletteBanner)
                        .tint(Theme.aiPurple)
                        .listRowBackground(Theme.surface)
                }

                Section("Confidentialité & Copyright EXIF") {
                    Toggle("Supprimer la position GPS", isOn: $settings.metadataPolicy.stripGPS)
                        .tint(Theme.success)
                        .listRowBackground(Theme.surface)

                    Toggle("Masquer boîtier / infos fabricant", isOn: $settings.metadataPolicy.stripDeviceDetails)
                        .tint(Theme.rawAmber)
                        .listRowBackground(Theme.surface)

                    TextField("Auteur (ex. David)", text: $settings.metadataPolicy.author)
                        .foregroundColor(Theme.textPrimary)
                        .listRowBackground(Theme.surface)

                    TextField("Copyright (ex. © 2026)", text: $settings.metadataPolicy.copyright)
                        .foregroundColor(Theme.textPrimary)
                        .listRowBackground(Theme.surface)

                    TextField("Légende / Description", text: $settings.metadataPolicy.caption)
                        .foregroundColor(Theme.textPrimary)
                        .listRowBackground(Theme.surface)
                }

                Section("Sortie prévue") {
                    let size = viewModel.projectedOutputSize
                    HStack {
                        Text("Résolution pipeline")
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(Int(size.width)) × \(Int(size.height)) px")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(Theme.textPrimary)
                    }
                    .listRowBackground(Theme.surface)

                    if viewModel.editState.frameSettings.isActive {
                        HStack {
                            Text("Cadre / Filigrane")
                                .foregroundColor(Theme.textSecondary)
                            Spacer()
                            Text(viewModel.editState.frameSettings.style.title)
                                .foregroundColor(Theme.success)
                        }
                        .listRowBackground(Theme.surface)
                    }

                    if let lut = viewModel.activeLUT {
                        HStack {
                            Text("LUT 3D active")
                                .foregroundColor(Theme.textSecondary)
                            Spacer()
                            Text("\(lut.name) (\(lut.dimension)³)")
                                .foregroundColor(Theme.rawAmber)
                        }
                        .listRowBackground(Theme.surface)
                    }

                    if let lastExportInfo {
                        Text(lastExportInfo)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.success)
                            .listRowBackground(Theme.surface)
                    }
                    if let statusMessage {
                        Text(statusMessage)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.accent)
                            .listRowBackground(Theme.surface)
                    }
                }

                Section {
                    Button {
                        exportAndSaveToPhotos()
                    } label: {
                        HStack {
                            Spacer()
                            if isExporting {
                                ProgressView().tint(.white).padding(.trailing, 8)
                            } else {
                                Image(systemName: "photo.badge.arrow.down")
                            }
                            Text("Enregistrer dans Photos")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                        }
                        .foregroundColor(.white)
                    }
                    .disabled(isExporting)
                    .listRowBackground(Theme.accent)

                    Button {
                        exportAndShare()
                    } label: {
                        HStack {
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                            Text("Partager / Enregistrer dans Fichiers")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                        }
                        .foregroundColor(Theme.textPrimary)
                    }
                    .disabled(isExporting)
                    .listRowBackground(Theme.surfaceElevated)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Exporter en haute qualité")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(isPresented: $showShareSheet) {
                if let shareURL {
                    ActivityShareSheet(items: [shareURL])
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func exportAndSaveToPhotos() {
        isExporting = true
        statusMessage = "Rendu pleine résolution…"
        lastExportInfo = nil

        Task {
            do {
                let file = try await viewModel.renderExport(settings: settings)
                try await viewModel.saveFileToPhotos(file)
                let kb = ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file)
                lastExportInfo = "Enregistré : \(file.fileName) · \(Int(file.pixelSize.width))×\(Int(file.pixelSize.height)) · \(kb)"
                statusMessage = nil
                viewModel.showToast("Exporté en \(file.format.rawValue)")
            } catch {
                statusMessage = nil
                viewModel.showError(error.localizedDescription)
            }
            isExporting = false
        }
    }

    private func exportAndShare() {
        isExporting = true
        statusMessage = "Préparation du fichier…"
        lastExportInfo = nil

        Task {
            do {
                let file = try await viewModel.renderExport(settings: settings)
                let kb = ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file)
                lastExportInfo = "Prêt : \(file.fileName) · \(Int(file.pixelSize.width))×\(Int(file.pixelSize.height)) · \(kb)"
                shareURL = file.fileURL
                statusMessage = nil
                showShareSheet = true
            } catch {
                statusMessage = nil
                viewModel.showError(error.localizedDescription)
            }
            isExporting = false
        }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
