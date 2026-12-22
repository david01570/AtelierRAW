import SwiftUI

struct AIToolsPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    var body: some View {
        VStack(spacing: 10) {
            // Sub-tab selector
            HStack(spacing: 6) {
                ForEach(AIToolTab.allCases) { tab in
                    let isSelected = viewModel.activeAITab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.activeAITab = tab
                            viewModel.isEraserBrushActive = (tab == .eraser)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.title)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(isSelected ? Theme.aiPurple : Theme.surface)
                        )
                    }
                }
            }
            .padding(.horizontal, 14)

            // Active AI section
            Group {
                switch viewModel.activeAITab {
                case .enhance:
                    autoEnhanceSection
                case .background:
                    backgroundSection
                case .eraser:
                    magicEraserSection
                case .upscale:
                    upscaleSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .onDisappear {
            viewModel.isEraserBrushActive = false
        }
    }

    private var autoEnhanceSection: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Amélioration Auto IA (local)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                    Text("Équilibre exposition, hautes lumières, ombres, vibrance et micro-netteté tout en laissant les curseurs modifiables.")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            Button {
                viewModel.runAutoEnhance()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                    Text("Optimiser la photo")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [Theme.aiPurple, Theme.accent],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var backgroundSection: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BackgroundReplacementMode.allCases) { mode in
                        let isSelected = viewModel.editState.backgroundMode == mode
                        Button {
                            viewModel.selectBackgroundMode(mode)
                        } label: {
                            Text(mode.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(isSelected ? .white : Theme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(isSelected ? Theme.aiPurple : Theme.surface)
                                )
                        }
                    }
                }
            }

            if viewModel.editState.backgroundMode == .portraitBlur {
                ProSlider(
                    title: "Intensité du flou IA",
                    value: $viewModel.editState.backgroundBlurRadius,
                    range: 2...60,
                    defaultValue: 22,
                    unit: "px",
                    accent: Theme.aiPurple,
                    scaleDisplay: 1,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .onChange(of: viewModel.editState.backgroundBlurRadius) { _, _ in
                    viewModel.scheduleRender()
                }
            } else if viewModel.editState.backgroundMode == .customColor {
                HStack(spacing: 10) {
                    Text("Couleur du fond")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                    ForEach(OverlayItem.presetColors, id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .stroke(viewModel.editState.backgroundColorHex == hex ? Theme.aiPurple : Color.white.opacity(0.25), lineWidth: 2)
                            )
                            .onTapGesture {
                                viewModel.mutateState { $0.backgroundColorHex = hex }
                            }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textMuted)
                    Text("Détourage 100 % hors-ligne via Apple Vision (iOS 17+)")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            }
        }
    }

    private var magicEraserSection: some View {
        VStack(spacing: 10) {
            ProSlider(
                title: "Taille du pinceau",
                value: Binding(
                    get: { Double(viewModel.eraserBrushSize) },
                    set: { viewModel.eraserBrushSize = CGFloat($0) }
                ),
                range: 0.015...0.12,
                defaultValue: 0.045,
                unit: "%",
                accent: Theme.aiPurple,
                scaleDisplay: 100
            )

            HStack(spacing: 10) {
                Text("\(viewModel.editState.eraserStrokes.count) zone(s) masquée(s)")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)

                Spacer()

                Button {
                    viewModel.undoLastEraserStroke()
                } label: {
                    Label("Annuler", systemImage: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.surface))
                        .foregroundColor(viewModel.editState.eraserStrokes.isEmpty ? Theme.textMuted : Theme.textPrimary)
                }
                .disabled(viewModel.editState.eraserStrokes.isEmpty)

                Button {
                    viewModel.clearEraserStrokes()
                } label: {
                    Label("Effacer", systemImage: "trash")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.surface))
                        .foregroundColor(viewModel.editState.eraserStrokes.isEmpty ? Theme.textMuted : Theme.danger)
                }
                .disabled(viewModel.editState.eraserStrokes.isEmpty)
            }

            Text("Peins directement sur l'objet à supprimer. Le remplissage multi-échelles est recalculé localement.")
                .font(.system(size: 10))
                .foregroundColor(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var upscaleSection: some View {
        let projected = viewModel.projectedOutputSize
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach(UpscaleFactor.allCases) { factor in
                    let isSelected = viewModel.editState.upscaleFactor == factor
                    Button {
                        viewModel.mutateState { $0.upscaleFactor = factor }
                    } label: {
                        VStack(spacing: 3) {
                            Text(factor.label)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Text(factor.subtitle)
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isSelected ? Theme.aiPurple : Theme.surface)
                        )
                    }
                }
            }

            if viewModel.editState.upscaleFactor != .none {
                ProSlider(
                    title: "Récupération des bords (sans halo)",
                    value: $viewModel.editState.upscaleEdgeRecovery,
                    range: 0...1,
                    defaultValue: 0.45,
                    unit: "%",
                    accent: Theme.aiPurple,
                    scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .onChange(of: viewModel.editState.upscaleEdgeRecovery) { _, _ in
                    viewModel.scheduleRender()
                }
            }

            HStack {
                Text("Sortie sans perte estimée :")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Text("\(Int(projected.width)) × \(Int(projected.height)) px")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(viewModel.editState.upscaleFactor == .none ? Theme.textPrimary : Theme.aiPurple)
            }
        }
    }
}
