import SwiftUI
import UIKit

/// Visual Snapshots (named edit variants) + Dominant 5-Color Palette Extractor & Banner toggle.
struct SnapshotsPaletteSheet: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var snapshotNameDraft = ""
    @State private var selectedTab = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Section", selection: $selectedTab) {
                    Text("Snapshots (\(viewModel.snapshots.count))").tag(0)
                    Text("Palette (5 couleurs)").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if selectedTab == 0 {
                    snapshotsSection
                } else {
                    paletteSection
                }

                Spacer()
            }
            .background(Theme.background)
            .navigationTitle("Variantes & Palette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var snapshotsSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                TextField("Nom de variante (ex. Ciné, N&B)…", text: $snapshotNameDraft)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))

                Button {
                    viewModel.saveSnapshot(named: snapshotNameDraft)
                    snapshotNameDraft = ""
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                        Text("Capturer")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
                }
            }
            .padding(.horizontal, 16)

            if viewModel.snapshots.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.down.right")
                        .font(.system(size: 32, weight: .light))
                        .foregroundColor(Theme.textMuted)
                    Text("Sauvegarde plusieurs variantes de la même photo (ex. Couleur, N&B, Portra) pour comparer et basculer en 1 tap.")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 28)
                .padding(.top, 36)
            } else {
                List {
                    ForEach(viewModel.snapshots) { snap in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(snap.name)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(Theme.textPrimary)
                                Text(snap.createdAt.formatted(date: .omitted, time: .shortened))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(Theme.textMuted)
                            }
                            Spacer()
                            Button("Charger") {
                                viewModel.applySnapshot(snap)
                                dismiss()
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.accent))

                            Button {
                                viewModel.deleteSnapshot(snap.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(Theme.danger)
                                    .padding(.leading, 6)
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
    }

    private var paletteSection: some View {
        VStack(spacing: 14) {
            if viewModel.extractedPalette.isEmpty {
                Text("Aucune palette calculée.")
                    .foregroundColor(Theme.textSecondary)
                    .padding(.top, 32)
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.extractedPalette) { sw in
                        Button {
                            UIPasteboard.general.string = sw.hex
                            viewModel.showToast("Copié : \(sw.hex)")
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(sw.color)
                                    .frame(width: 56, height: 42)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(Color.white.opacity(0.18), lineWidth: 0.7)
                                    )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sw.hex)
                                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.textPrimary)
                                    Text(String(format: "%.0f %% de la scène", sw.weight * 100))
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 13))
                                    .foregroundColor(Theme.textMuted)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                        }
                    }
                }
                .padding(.horizontal, 16)

                Toggle(isOn: Binding(
                    get: { viewModel.editState.showPaletteBanner },
                    set: { val in viewModel.mutateState { $0.showPaletteBanner = val } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bandeau palette sous la photo")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                        Text("Affiché sur le canevas et inclus à l'export.")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textSecondary)
                    }
                }
                .tint(Theme.accent)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                .padding(.horizontal, 16)
            }
        }
    }
}
