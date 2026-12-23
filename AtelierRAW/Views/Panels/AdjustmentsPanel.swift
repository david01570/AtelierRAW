import SwiftUI

struct AdjustmentsPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    private var visibleCategories: [AdjustmentCategory] {
        viewModel.isRAWDocument ? AdjustmentCategory.allCases : AdjustmentCategory.allCases.filter { $0 != .raw }
    }

    var body: some View {
        VStack(spacing: 10) {
            // Sub-category bar
            HStack(spacing: 6) {
                ForEach(visibleCategories) { cat in
                    let isSelected = viewModel.activeAdjustCategory == cat
                    let tintColor = cat == .raw ? Theme.rawAmber : Theme.accent
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.activeAdjustCategory = cat
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: cat.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                            Text(cat.title)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? tintColor.opacity(0.88) : Theme.surface)
                        )
                    }
                }

                Spacer()

                if viewModel.editState.hasColorOrToneChanges {
                    Button {
                        viewModel.resetAdjustments()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .padding(6)
                            .background(Circle().fill(Theme.surface))
                    }
                }
            }
            .padding(.horizontal, 14)

            // Scrollable sliders
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    switch viewModel.activeAdjustCategory {
                    case .light:
                        lightSliders
                    case .color:
                        colorSliders
                    case .detail:
                        detailSliders
                    case .effects:
                        effectSliders
                    case .raw:
                        rawSliders
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .frame(maxHeight: 162)
        }
        .onChange(of: viewModel.editState) { _, _ in
            viewModel.scheduleRender()
        }
    }

    @ViewBuilder
    private var lightSliders: some View {
        slider("Exposition", value: $viewModel.editState.exposure, range: -3...3, unit: " EV", precision: 2, scale: 1)
        slider("Contraste", value: $viewModel.editState.contrast, range: -1...1)
        slider("Hautes lumières", value: $viewModel.editState.highlights, range: -1...1)
        slider("Ombres", value: $viewModel.editState.shadows, range: -1...1)
        slider("Blancs", value: $viewModel.editState.whites, range: -1...1)
        slider("Noirs", value: $viewModel.editState.blacks, range: -1...1)
        slider("Luminosité", value: $viewModel.editState.brightness, range: -0.5...0.5, scale: 200)
        slider("Gamma", value: $viewModel.editState.gamma, range: -1...1)
    }

    @ViewBuilder
    private var colorSliders: some View {
        Toggle(isOn: Binding(
            get: { viewModel.editState.blackAndWhite },
            set: { newValue in viewModel.mutateState { $0.blackAndWhite = newValue } }
        )) {
            Label("Noir & Blanc pur", systemImage: "circle.lefthalf.filled")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
        }
        .tint(Theme.accent)
        .padding(.vertical, 2)

        slider("Température", value: $viewModel.editState.temperature, range: -100...100, unit: "K", accent: Color.orange, scale: 1)
        slider("Teinte", value: $viewModel.editState.tint, range: -100...100, accent: Color.pink, scale: 1)
        slider("Vibrance", value: $viewModel.editState.vibrance, range: -1...1)
        slider("Saturation", value: $viewModel.editState.saturation, range: -1...1)
        slider("Décalage teinte", value: $viewModel.editState.hue, range: -180...180, unit: "°", scale: 1)
    }

    @ViewBuilder
    private var detailSliders: some View {
        slider("Netteté luminance", value: $viewModel.editState.sharpness, range: 0...2, precision: 2, scale: 1)
        slider("Clarté (micro-contraste)", value: $viewModel.editState.clarity, range: -1...1)
        slider("Correction du voile (Dehaze)", value: $viewModel.editState.dehaze, range: -1...1, accent: Theme.rawAmber)
        slider("Réduction bruit", value: $viewModel.editState.noiseReduction, range: 0...1)
    }

    @ViewBuilder
    private var effectSliders: some View {
        slider("Vignettage classique", value: $viewModel.editState.vignette, range: -1...1)
        slider("Vignettage déplaçable", value: $viewModel.editState.movableVignette.intensity, range: -1...1, accent: Theme.aiPurple)
        if !viewModel.editState.movableVignette.isNeutral {
            slider("Rayon vignettage", value: $viewModel.editState.movableVignette.radius, range: 0.2...1.5, defaultValue: 0.72, accent: Theme.aiPurple)
            slider("Douceur contour", value: $viewModel.editState.movableVignette.softness, range: 0.1...1.0, defaultValue: 0.65, accent: Theme.aiPurple)
            slider("Centre X (sujet)", value: $viewModel.editState.movableVignette.centerX, range: 0.0...1.0, defaultValue: 0.5, accent: Theme.aiPurple)
            slider("Centre Y (sujet)", value: $viewModel.editState.movableVignette.centerY, range: 0.0...1.0, defaultValue: 0.5, accent: Theme.aiPurple)
        }
        slider("Voile mat (Fade)", value: $viewModel.editState.fade, range: 0...1)
        slider("Grain argentique", value: $viewModel.editState.grain, range: 0...1)
        slider("Halo doux (Bloom)", value: $viewModel.editState.bloom, range: 0...1)
        slider("Halation cinéma (800T)", value: $viewModel.editState.creativeStudio.halation, range: 0...1, accent: Color.orange)
    }

    @ViewBuilder
    private var rawSliders: some View {
        HStack(spacing: 6) {
            Image(systemName: "r.square.fill")
                .foregroundColor(Theme.rawAmber)
            Text("Développement capteur RAW (CIRAWFilter 16 bits)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.rawAmber)
            Spacer()
        }
        slider("Boost dynamique", value: $viewModel.editState.rawBoost, range: 0...1, defaultValue: 0.5, accent: Theme.rawAmber)
        slider("Récup. ombres RAW", value: $viewModel.editState.rawShadowBias, range: -1...1, defaultValue: 0, accent: Theme.rawAmber)
        slider("Tone Map local", value: $viewModel.editState.rawLocalToneMap, range: 0...1, defaultValue: 0, accent: Theme.rawAmber)
        slider("Détails capteur", value: $viewModel.editState.rawDetail, range: 0...1, defaultValue: 0, accent: Theme.rawAmber)
        slider("Bruit luminance", value: $viewModel.editState.rawLuminanceNoise, range: 0...1, defaultValue: 0.15, accent: Theme.rawAmber)
        slider("Bruit chroma", value: $viewModel.editState.rawColorNoise, range: 0...1, defaultValue: 0.25, accent: Theme.rawAmber)
        Toggle(isOn: Binding(
            get: { viewModel.editState.rawLensCorrection },
            set: { val in viewModel.mutateState { $0.rawLensCorrection = val } }
        )) {
            Text("Correction optique objectif")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textPrimary)
        }
        .tint(Theme.rawAmber)
    }

    private func slider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        defaultValue: Double = 0,
        unit: String = "",
        accent: Color = Theme.accent,
        precision: Int = 0,
        scale: Double = 100
    ) -> some View {
        ProSlider(
            title: title,
            value: value,
            range: range,
            defaultValue: defaultValue,
            unit: unit,
            accent: accent,
            precision: precision,
            scaleDisplay: scale,
            onEditingBegan: { viewModel.beginInteractiveChange() },
            onEditingEnded: { viewModel.endInteractiveChange() }
        )
    }
}
