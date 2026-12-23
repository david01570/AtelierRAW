import SwiftUI

struct PresetsPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    var body: some View {
        VStack(spacing: 9) {
            // Custom user presets row + Save button
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        viewModel.presetNameDraft = ""
                        viewModel.showSavePresetAlert = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 13))
                            Text("Sauver look")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.rawAmber))
                    }

                    ForEach(viewModel.customPresets) { preset in
                        HStack(spacing: 4) {
                            Button {
                                viewModel.applyCustomPreset(preset)
                            } label: {
                                Text(preset.name)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(Theme.textPrimary)
                                    .lineLimit(1)
                            }
                            Button {
                                viewModel.deleteCustomPreset(preset.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(Theme.textMuted)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.surfaceElevated))
                    }
                }
                .padding(.horizontal, 14)
            }

            // Cult Analog Film Stocks row (Portra 400, CineStill 800T, Velvia 50, Ektachrome, HP5, Tri-X)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FilmStockID.allCases) { stock in
                        let isSelected = viewModel.editState.filmStock == stock
                        Button {
                            viewModel.mutateState { $0.filmStock = stock }
                        } label: {
                            HStack(spacing: 5) {
                                Text(stock.badge)
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .foregroundColor(isSelected ? .black : stock.accentColor)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(isSelected ? Color.white : stock.accentColor.opacity(0.18))
                                    )
                                Text(stock.name)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(isSelected ? .white : Theme.textSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isSelected ? stock.accentColor.opacity(0.85) : Theme.surface)
                            )
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            // Built-in photographic filter strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(FilterPreset.all) { preset in
                        let isSelected = viewModel.editState.selectedPresetID == preset.id
                        Button {
                            viewModel.mutateState { $0.selectedPresetID = preset.id }
                        } label: {
                            VStack(spacing: 5) {
                                Group {
                                    if let thumb = viewModel.presetThumbnails[preset.id] {
                                        Image(uiImage: thumb)
                                            .resizable()
                                            .scaledToFill()
                                    } else {
                                        Rectangle()
                                            .fill(Theme.surfaceElevated)
                                            .overlay(Image(systemName: "camera.filters").foregroundColor(Theme.textMuted))
                                    }
                                }
                                .frame(width: 58, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(isSelected ? Theme.accent : Color.white.opacity(0.08), lineWidth: isSelected ? 2 : 0.7)
                                )

                                Text(preset.name)
                                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? Theme.accent : Theme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            if viewModel.editState.filmStock != .none {
                ProSlider(
                    title: "Intensité pellicule \(viewModel.editState.filmStock.name)",
                    value: $viewModel.editState.filmStockIntensity,
                    range: 0...1, defaultValue: 1.0, unit: "%",
                    accent: viewModel.editState.filmStock.accentColor, scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .padding(.horizontal, 16)
                .onChange(of: viewModel.editState.filmStockIntensity) { _, _ in viewModel.scheduleRender() }
            } else if viewModel.editState.selectedPresetID != FilterPreset.noneID {
                ProSlider(
                    title: "Intensité du filtre",
                    value: $viewModel.editState.presetIntensity,
                    range: 0...1, defaultValue: 1.0, unit: "%", scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .padding(.horizontal, 16)
                .onChange(of: viewModel.editState.presetIntensity) { _, _ in viewModel.scheduleRender() }
            }
        }
        .padding(.bottom, 6)
    }
}
