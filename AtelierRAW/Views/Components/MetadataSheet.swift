import SwiftUI

struct MetadataSheet: View {
    let document: ImageDocument
    let projectedSize: CGSize
    let upscaleFactor: UpscaleFactor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Document") {
                    ForEach(Array(document.metadataRows.enumerated()), id: \.offset) { _, row in
                        HStack {
                            Text(row.0)
                                .foregroundColor(Theme.textSecondary)
                            Spacer()
                            Text(row.1)
                                .font(.system(.body, design: .monospaced))
                                .foregroundColor(Theme.textPrimary)
                                .multilineTextAlignment(.trailing)
                        }
                        .listRowBackground(Theme.surface)
                    }
                }

                Section("Pipeline de sortie") {
                    HStack {
                        Text("Upscaling actif")
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(upscaleFactor.label) (\(upscaleFactor.subtitle))")
                            .foregroundColor(upscaleFactor == .none ? Theme.textPrimary : Theme.aiPurple)
                    }
                    .listRowBackground(Theme.surface)

                    HStack {
                        Text("Sortie estimée")
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(Int(projectedSize.width)) × \(Int(projectedSize.height)) px")
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(Theme.accent)
                    }
                    .listRowBackground(Theme.surface)

                    HStack {
                        Text("Moteur interne")
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("Metal · RGBA16F (linéaire)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(Theme.textPrimary)
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Métadonnées & EXIF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
