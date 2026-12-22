import SwiftUI

enum CropAspectPreset: String, CaseIterable, Identifiable {
    case free = "Libre"
    case original = "Orig."
    case square = "1:1"
    case portrait45 = "4:5"
    case photo32 = "3:2"
    case photo43 = "4:3"
    case wide169 = "16:9"
    case story916 = "9:16"

    var id: String { rawValue }

    var ratio: CGFloat? {
        switch self {
        case .free, .original: return nil
        case .square: return 1.0
        case .portrait45: return 4.0 / 5.0
        case .photo32: return 3.0 / 2.0
        case .photo43: return 4.0 / 3.0
        case .wide169: return 16.0 / 9.0
        case .story916: return 9.0 / 16.0
        }
    }
}

struct CropTransformPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    @Binding var selectedAspect: CropAspectPreset

    var body: some View {
        VStack(spacing: 12) {
            // Quick rotate / flip / reset buttons
            HStack(spacing: 8) {
                actionButton(icon: "rotate.left", label: "-90°") {
                    viewModel.mutateState { $0.quarterTurns = ($0.quarterTurns + 3) % 4 }
                }
                actionButton(icon: "rotate.right", label: "+90°") {
                    viewModel.mutateState { $0.quarterTurns = ($0.quarterTurns + 1) % 4 }
                }
                actionButton(icon: "arrow.left.and.right.righttriangle.left.righttriangle.right", label: "Miroir H", active: viewModel.editState.flipHorizontal) {
                    viewModel.mutateState { $0.flipHorizontal.toggle() }
                }
                actionButton(icon: "arrow.up.and.down.righttriangle.up.righttriangle.down", label: "Miroir V", active: viewModel.editState.flipVertical) {
                    viewModel.mutateState { $0.flipVertical.toggle() }
                }
                actionButton(icon: "arrow.counterclockwise", label: "Réinit.") {
                    selectedAspect = .free
                    viewModel.mutateState { $0.resetGeometry() }
                }
            }
            .padding(.horizontal, 14)

            // Straighten wheel slider
            ProSlider(
                title: "Redresser horizon",
                value: $viewModel.editState.straightenDegrees,
                range: -45...45,
                defaultValue: 0,
                unit: "°",
                precision: 1,
                scaleDisplay: 1,
                onEditingBegan: { viewModel.beginInteractiveChange() },
                onEditingEnded: { viewModel.endInteractiveChange() }
            )
            .padding(.horizontal, 16)
            .onChange(of: viewModel.editState.straightenDegrees) { _, _ in
                viewModel.scheduleRender()
            }

            // Aspect ratio presets
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CropAspectPreset.allCases) { preset in
                        let isSelected = selectedAspect == preset
                        Button {
                            selectedAspect = preset
                            applyAspectPreset(preset)
                        } label: {
                            Text(preset.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(isSelected ? .white : Theme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(isSelected ? Theme.accent : Theme.surface)
                                )
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.bottom, 6)
    }

    private func actionButton(icon: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(label)
                    .font(.system(size: 10, weight: .medium))
            }
            .foregroundColor(active ? .white : Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(active ? Theme.accent : Theme.surface)
            )
        }
    }

    private func applyAspectPreset(_ preset: CropAspectPreset) {
        if preset == .free || preset == .original {
            viewModel.mutateState { $0.cropRect = .full }
            return
        }
        guard let targetRatio = preset.ratio,
              let image = viewModel.renderedPreviewImage,
              image.size.height > 0 else { return }

        let currentRatio = image.size.width / image.size.height
        let w: CGFloat
        let h: CGFloat
        if targetRatio > currentRatio {
            w = 1.0
            h = max(0.15, min(1.0, currentRatio / targetRatio))
        } else {
            h = 1.0
            w = max(0.15, min(1.0, targetRatio / currentRatio))
        }
        let rect = NormalizedCropRect(x: (1.0 - w) / 2.0, y: (1.0 - h) / 2.0, width: w, height: h)
        viewModel.mutateState { $0.cropRect = rect }
    }
}
