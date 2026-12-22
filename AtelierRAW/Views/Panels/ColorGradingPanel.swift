import SwiftUI

struct ColorGradingPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    @State private var selectedCurveChannel: ToneCurveChannel = .master
    @State private var selectedHSLBand: HSLColorBand = .blue

    var body: some View {
        VStack(spacing: 10) {
            // Sub-tab bar
            HStack(spacing: 6) {
                ForEach(ProColorTab.allCases) { tab in
                    let isSelected = viewModel.activeProColorTab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.activeProColorTab = tab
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
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Theme.accent : Theme.surface)
                        )
                    }
                }

                if viewModel.editState.hasProColorChanges {
                    Button {
                        viewModel.resetProColor()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .padding(6)
                            .background(Circle().fill(Theme.surface))
                    }
                }
            }
            .padding(.horizontal, 14)

            Group {
                switch viewModel.activeProColorTab {
                case .curves:
                    ToneCurveEditorView(
                        curves: $viewModel.editState.toneCurves,
                        selectedChannel: $selectedCurveChannel,
                        histogram: viewModel.histogram,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    .onChange(of: viewModel.editState.toneCurves) { _, _ in
                        viewModel.scheduleRender()
                    }

                case .hsl:
                    hslMixerSection

                case .grading:
                    colorWheelsSection

                case .lut:
                    lutSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }

    private var hslMixerSection: some View {
        let bandBinding = Binding<HSLAdjustment>(
            get: { viewModel.editState.hslMixer.adjustment(for: selectedHSLBand) },
            set: { viewModel.editState.hslMixer.setAdjustment($0, for: selectedHSLBand) }
        )

        return VStack(spacing: 10) {
            // 8 color swatches
            HStack(spacing: 6) {
                ForEach(HSLColorBand.allCases) { band in
                    let selected = selectedHSLBand == band
                    let edited = !viewModel.editState.hslMixer.adjustment(for: band).isNeutral
                    Button {
                        selectedHSLBand = band
                    } label: {
                        VStack(spacing: 3) {
                            Circle()
                                .fill(band.swatchColor)
                                .frame(width: selected ? 26 : 20, height: selected ? 26 : 20)
                                .overlay(
                                    Circle()
                                        .stroke(selected ? Color.white : Color.clear, lineWidth: 2)
                                )
                            Circle()
                                .fill(edited ? Color.white : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            HStack {
                Text("Mixeur \(selectedHSLBand.title)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(selectedHSLBand.swatchColor)
                Spacer()
                if !bandBinding.wrappedValue.isNeutral {
                    Button("Réinit.") {
                        viewModel.mutateState { $0.hslMixer.setAdjustment(HSLAdjustment(), for: selectedHSLBand) }
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                }
            }

            ProSlider(
                title: "Teinte",
                value: Binding(get: { bandBinding.wrappedValue.hue }, set: { bandBinding.wrappedValue.hue = $0 }),
                range: -1...1,
                accent: selectedHSLBand.swatchColor,
                onEditingBegan: { viewModel.beginInteractiveChange() },
                onEditingEnded: { viewModel.endInteractiveChange() }
            )
            ProSlider(
                title: "Saturation",
                value: Binding(get: { bandBinding.wrappedValue.saturation }, set: { bandBinding.wrappedValue.saturation = $0 }),
                range: -1...1,
                accent: selectedHSLBand.swatchColor,
                onEditingBegan: { viewModel.beginInteractiveChange() },
                onEditingEnded: { viewModel.endInteractiveChange() }
            )
            ProSlider(
                title: "Luminance",
                value: Binding(get: { bandBinding.wrappedValue.luminance }, set: { bandBinding.wrappedValue.luminance = $0 }),
                range: -1...1,
                accent: selectedHSLBand.swatchColor,
                onEditingBegan: { viewModel.beginInteractiveChange() },
                onEditingEnded: { viewModel.endInteractiveChange() }
            )
        }
        .onChange(of: viewModel.editState.hslMixer) { _, _ in
            viewModel.scheduleRender()
        }
    }

    private var colorWheelsSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ColorWheelView(
                    title: "Ombres",
                    value: $viewModel.editState.colorGrading.shadows,
                    diameter: 82,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ColorWheelView(
                    title: "Moyens",
                    value: $viewModel.editState.colorGrading.midtones,
                    diameter: 82,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ColorWheelView(
                    title: "Hautes lum.",
                    value: $viewModel.editState.colorGrading.highlights,
                    diameter: 82,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
            }
            .frame(maxWidth: .infinity)

            ProSlider(
                title: "Balance Ombres ↔ Hautes lumières",
                value: $viewModel.editState.colorGrading.balance,
                range: -1...1,
                accent: Theme.rawAmber,
                onEditingBegan: { viewModel.beginInteractiveChange() },
                onEditingEnded: { viewModel.endInteractiveChange() }
            )
            Text("Double-tape une roue pour la remettre à zéro.")
                .font(.system(size: 10))
                .foregroundColor(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: viewModel.editState.colorGrading) { _, _ in
            viewModel.scheduleRender()
        }
    }

    private var lutSection: some View {
        VStack(spacing: 10) {
            if let lut = viewModel.activeLUT, let ref = viewModel.editState.activeLUT {
                HStack(spacing: 10) {
                    Image(systemName: "cube.fill")
                        .font(.system(size: 20))
                        .foregroundColor(Theme.rawAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lut.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Theme.textPrimary)
                        Text("LUT 3D \(lut.dimension)×\(lut.dimension)×\(lut.dimension) (.cube)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(Theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        viewModel.clearLUT()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Theme.danger)
                            .font(.system(size: 18))
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))

                ProSlider(
                    title: "Intensité de la LUT",
                    value: Binding(
                        get: { ref.intensity },
                        set: { newVal in
                            viewModel.editState.activeLUT?.intensity = newVal
                            viewModel.scheduleRender()
                        }
                    ),
                    range: 0...1,
                    defaultValue: 1.0,
                    unit: "%",
                    accent: Theme.rawAmber,
                    scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
            } else {
                Text("Importe n'importe quelle LUT 3D standard au format Adobe / DaVinci `.cube` pour appliquer un étalonnage cinéma.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                viewModel.showLUTPicker = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.down")
                    Text(viewModel.activeLUT == nil ? "Importer une LUT .cube" : "Remplacer la LUT .cube")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
            }
        }
    }
}
