import SwiftUI

struct AIToolsPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    var body: some View {
        VStack(spacing: 10) {
            // Sub-tab selector
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(AIToolTab.allCases) { tab in
                        let isSelected = viewModel.activeAITab == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                viewModel.activeAITab = tab
                                viewModel.isRetouchBrushActive = (tab == .retouch)
                                if tab != .retouch {
                                    viewModel.isPickingCloneSource = false
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.systemImage)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(tab.title)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(isSelected ? .white : Theme.textSecondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Theme.aiPurple : Theme.surface)
                            )
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            // Active AI section
            Group {
                switch viewModel.activeAITab {
                case .enhance:
                    autoEnhanceSection
                case .localMask:
                    localMaskSection
                case .background:
                    backgroundSection
                case .retouch:
                    retouchSection
                case .upscale:
                    upscaleSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .onDisappear {
            viewModel.isRetouchBrushActive = false
            viewModel.isPickingCloneSource = false
        }
    }

    private var autoEnhanceSection: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Amélioration Auto IA (local)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Text("Équilibre exposition, hautes lumières, ombres, vibrance et micro-netteté tout en laissant les curseurs modifiables.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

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

    private var localMaskSection: some View {
        let targetBinding = Binding<LocalMaskAdjustment>(
            get: {
                viewModel.activeLocalMaskTarget == .subject
                    ? viewModel.editState.subjectMaskAdjustment
                    : viewModel.editState.backgroundMaskAdjustment
            },
            set: { newVal in
                if viewModel.activeLocalMaskTarget == .subject {
                    viewModel.editState.subjectMaskAdjustment = newVal
                } else {
                    viewModel.editState.backgroundMaskAdjustment = newVal
                }
            }
        )

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(LocalMaskTarget.allCases) { target in
                    let selected = viewModel.activeLocalMaskTarget == target
                    Button {
                        viewModel.activeLocalMaskTarget = target
                        viewModel.ensureForegroundMaskIfNeeded()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: target.systemImage)
                                .font(.system(size: 11))
                            Text(target.title)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(selected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(selected ? Theme.aiPurple : Theme.surface))
                    }
                }

                if !viewModel.hasForegroundMask {
                    Button {
                        viewModel.ensureForegroundMaskIfNeeded()
                    } label: {
                        Text("Détecter")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.accent))
                    }
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    ProSlider(
                        title: "Exposition (\(viewModel.activeLocalMaskTarget.title))",
                        value: Binding(get: { targetBinding.wrappedValue.exposure }, set: { targetBinding.wrappedValue.exposure = $0 }),
                        range: -2...2, unit: " EV", accent: Theme.aiPurple, precision: 2, scaleDisplay: 1,
                        onEditingBegan: {
                            viewModel.ensureForegroundMaskIfNeeded()
                            viewModel.beginInteractiveChange()
                        },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Contraste",
                        value: Binding(get: { targetBinding.wrappedValue.contrast }, set: { targetBinding.wrappedValue.contrast = $0 }),
                        range: -1...1, accent: Theme.aiPurple,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Température",
                        value: Binding(get: { targetBinding.wrappedValue.temperature }, set: { targetBinding.wrappedValue.temperature = $0 }),
                        range: -80...80, unit: "K", accent: Theme.rawAmber, scaleDisplay: 1,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Vibrance",
                        value: Binding(get: { targetBinding.wrappedValue.vibrance }, set: { targetBinding.wrappedValue.vibrance = $0 }),
                        range: -1...1, accent: Theme.aiPurple,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Saturation",
                        value: Binding(get: { targetBinding.wrappedValue.saturation }, set: { targetBinding.wrappedValue.saturation = $0 }),
                        range: -1...1, accent: Theme.aiPurple,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Clarté / Flou doux",
                        value: Binding(get: { targetBinding.wrappedValue.clarity }, set: { targetBinding.wrappedValue.clarity = $0 }),
                        range: -1...1, accent: Theme.aiPurple,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Netteté",
                        value: Binding(get: { targetBinding.wrappedValue.sharpness }, set: { targetBinding.wrappedValue.sharpness = $0 }),
                        range: 0...1.5, accent: Theme.aiPurple, precision: 2, scaleDisplay: 1,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                }
            }
            .frame(maxHeight: 132)
        }
        .onChange(of: viewModel.editState.subjectMaskAdjustment) { _, _ in viewModel.scheduleRender() }
        .onChange(of: viewModel.editState.backgroundMaskAdjustment) { _, _ in viewModel.scheduleRender() }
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

    private var retouchSection: some View {
        VStack(spacing: 8) {
            // Mode switch: Magic Eraser vs Clone Stamp
            HStack(spacing: 8) {
                ForEach(RetouchSubMode.allCases) { mode in
                    let isSelected = viewModel.activeRetouchMode == mode
                    Button {
                        viewModel.activeRetouchMode = mode
                        viewModel.isRetouchBrushActive = true
                        if mode == .cloneStamp && viewModel.cloneSourcePoint == nil {
                            viewModel.isPickingCloneSource = true
                            viewModel.showToast("Touche la zone à dupliquer")
                        } else {
                            viewModel.isPickingCloneSource = false
                        }
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(isSelected ? .white : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(isSelected ? (mode == .cloneStamp ? Theme.rawAmber : Theme.aiPurple) : Theme.surface))
                    }
                }
            }

            ProSlider(
                title: "Taille du pinceau (loupe ×2,6 active)",
                value: Binding(
                    get: { Double(viewModel.retouchBrushSize) },
                    set: { viewModel.retouchBrushSize = CGFloat($0) }
                ),
                range: 0.015...0.12,
                defaultValue: 0.045,
                unit: "%",
                accent: viewModel.activeRetouchMode == .cloneStamp ? Theme.rawAmber : Theme.aiPurple,
                scaleDisplay: 100
            )

            if viewModel.activeRetouchMode == .cloneStamp {
                HStack(spacing: 8) {
                    Button {
                        viewModel.isPickingCloneSource = true
                        viewModel.showToast("Touche le point source à copier")
                    } label: {
                        Label(viewModel.cloneSourcePoint == nil ? "Choisir source" : "Changer source", systemImage: "scope")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(viewModel.isPickingCloneSource ? Theme.rawAmber : Theme.surfaceElevated))
                    }

                    Spacer()

                    Button {
                        viewModel.undoLastCloneStroke()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(7)
                            .background(Circle().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.cloneStrokes.isEmpty ? Theme.textMuted : Theme.textPrimary)
                    }
                    .disabled(viewModel.editState.cloneStrokes.isEmpty)

                    Button {
                        viewModel.clearCloneStrokes()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(7)
                            .background(Circle().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.cloneStrokes.isEmpty ? Theme.textMuted : Theme.danger)
                    }
                    .disabled(viewModel.editState.cloneStrokes.isEmpty)
                }
            } else {
                HStack(spacing: 10) {
                    Text("\(viewModel.editState.eraserStrokes.count) zone(s) gommée(s)")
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
            }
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
