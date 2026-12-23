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
                            viewModel.scheduleRender(immediate: true)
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
                            .background(Capsule().fill(isSelected ? Theme.aiPurple : Theme.surface))
                        }
                    }
                }
                .padding(.horizontal, 14)
            }

            Group {
                switch viewModel.activeAITab {
                case .enhance:
                    autoUltraHDSection
                case .portrait:
                    portraitSection
                case .localMask:
                    localMaskSection
                case .gradients:
                    gradientsSection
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

    // MARK: - Smart Auto Parfait & Auto Ultra-HD

    private var autoUltraHDSection: some View {
        VStack(spacing: 8) {
            Button {
                viewModel.runSmartAutoPerfect()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .bold))
                    Text("Auto Parfait (analyse intelligente)")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    LinearGradient(
                        colors: [Theme.accent, Theme.aiPurple, Theme.rawAmber],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }

            if let report = viewModel.smartAutoReport {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.success)
                    Text(report.summaryLine)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.surface))
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.runAutoUltraHD()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.sparkles")
                        Text(viewModel.editState.autoUHD.isEnabled ? "Ultra-HD actif" : "Auto Ultra-HD 2×")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(viewModel.editState.autoUHD.isEnabled ? Theme.aiPurple : Theme.surfaceElevated))
                }

                Toggle("2× auto", isOn: $viewModel.editState.autoUHD.boostResolution2x)
                    .font(.system(size: 11, weight: .semibold))
                    .tint(Theme.aiPurple)
                    .fixedSize()
            }

            if viewModel.editState.autoUHD.isEnabled {
                ProSlider(
                    title: "Intensité optimisation Ultra-HD",
                    value: $viewModel.editState.autoUHD.intensity,
                    range: 0.1...1.0, defaultValue: 0.78, unit: "%", accent: Theme.aiPurple, scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .onChange(of: viewModel.editState.autoUHD.intensity) { _, _ in viewModel.scheduleRender() }
            }
        }
    }

    // MARK: - Portrait AI, Face Privacy Blur & Smart Auto-Crop

    private var portraitSection: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    Button {
                        viewModel.detectFacesIfNeeded(force: true)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "faceid")
                            Text(viewModel.detectedFaceCount > 0 ? "\(viewModel.detectedFaceCount) visage(s) détecté(s)" : "Détecter les visages")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(viewModel.detectedFaceCount > 0 ? Theme.success : Theme.accent))
                    }

                    Spacer()

                    Menu {
                        Button("Carré 1:1 (visages)") { viewModel.applySmartAutoCrop(targetRatio: 1.0) }
                        Button("Portrait 4:5") { viewModel.applySmartAutoCrop(targetRatio: 4.0 / 5.0) }
                        Button("Story 9:16") { viewModel.applySmartAutoCrop(targetRatio: 9.0 / 16.0) }
                        Button("Paysage 16:9") { viewModel.applySmartAutoCrop(targetRatio: 16.0 / 9.0) }
                    } label: {
                        Label("Auto-crop", systemImage: "crop")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Theme.rawAmber)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Theme.surface))
                    }
                }

                ProSlider(
                    title: "Lissage peau doux",
                    value: $viewModel.editState.portrait.skinSmoothing,
                    range: 0...1, accent: Theme.aiPurple,
                    onEditingBegan: {
                        viewModel.detectFacesIfNeeded()
                        viewModel.beginInteractiveChange()
                    },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )

                ProSlider(
                    title: "Éclairage visage",
                    value: $viewModel.editState.portrait.faceBrighten,
                    range: 0...1, accent: Theme.rawAmber,
                    onEditingBegan: {
                        viewModel.detectFacesIfNeeded()
                        viewModel.beginInteractiveChange()
                    },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )

                Toggle("Correction yeux rouges", isOn: Binding(
                    get: { viewModel.editState.portrait.redEyeCorrection },
                    set: { val in viewModel.mutateState { $0.portrait.redEyeCorrection = val } }
                ))
                .font(.system(size: 12, weight: .medium))
                .tint(Theme.accent)

                Toggle("Flouter les visages (Confidentialité)", isOn: Binding(
                    get: { viewModel.editState.portrait.privacyBlurFaces },
                    set: { val in
                        viewModel.detectFacesIfNeeded()
                        viewModel.mutateState { $0.portrait.privacyBlurFaces = val }
                    }
                ))
                .font(.system(size: 12, weight: .semibold))
                .tint(Theme.danger)

                if viewModel.editState.portrait.privacyBlurFaces {
                    HStack(spacing: 8) {
                        ForEach(FacePrivacyBlurStyle.allCases) { style in
                            let selected = viewModel.editState.portrait.privacyBlurStyle == style
                            Button {
                                viewModel.mutateState { $0.portrait.privacyBlurStyle = style }
                            } label: {
                                Text(style.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(selected ? .white : Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(selected ? Theme.danger : Theme.surface))
                            }
                        }
                    }

                    ProSlider(
                        title: "Intensité du masquage",
                        value: $viewModel.editState.portrait.privacyBlurStrength,
                        range: 0.15...1.0, defaultValue: 0.65, unit: "%", accent: Theme.danger, scaleDisplay: 100,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                }
            }
        }
        .frame(maxHeight: 155)
        .onChange(of: viewModel.editState.portrait) { _, _ in viewModel.scheduleRender() }
    }

    // MARK: - Local AI Mask (Subject vs Background)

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
                            Image(systemName: target.systemImage).font(.system(size: 11))
                            Text(target.title).font(.system(size: 11, weight: .semibold))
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

            localAdjustmentSliders(binding: targetBinding, prefix: viewModel.activeLocalMaskTarget.title, autoMask: true)
        }
        .onChange(of: viewModel.editState.subjectMaskAdjustment) { _, _ in viewModel.scheduleRender() }
        .onChange(of: viewModel.editState.backgroundMaskAdjustment) { _, _ in viewModel.scheduleRender() }
    }

    // MARK: - Gradient Masks (Linear & Radial, Lightroom-style)

    private var gradientsSection: some View {
        let isLinear = (viewModel.activeGradientKind == .linear)
        let adjBinding = Binding<LocalMaskAdjustment>(
            get: {
                isLinear ? viewModel.editState.linearGradientMask.adjustment : viewModel.editState.radialGradientMask.adjustment
            },
            set: { newVal in
                if isLinear {
                    viewModel.editState.linearGradientMask.isEnabled = true
                    viewModel.editState.linearGradientMask.adjustment = newVal
                } else {
                    viewModel.editState.radialGradientMask.isEnabled = true
                    viewModel.editState.radialGradientMask.adjustment = newVal
                }
            }
        )

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(GradientMaskKind.allCases) { kind in
                    let selected = viewModel.activeGradientKind == kind
                    Button {
                        viewModel.activeGradientKind = kind
                        viewModel.scheduleRender(immediate: true)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: kind.systemImage).font(.system(size: 11))
                            Text(kind.title).font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(selected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(selected ? Theme.aiPurple : Theme.surface))
                    }
                }

                // Ruby-red mask proof toggle
                Button {
                    viewModel.showGradientMaskOverlay.toggle()
                    viewModel.scheduleRender(immediate: true)
                } label: {
                    Image(systemName: viewModel.showGradientMaskOverlay ? "eye.fill" : "eye.slash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(viewModel.showGradientMaskOverlay ? .white : Theme.textSecondary)
                        .padding(7)
                        .background(Circle().fill(viewModel.showGradientMaskOverlay ? Theme.danger : Theme.surface))
                }

                // Invert mask
                Button {
                    viewModel.mutateState { state in
                        if isLinear {
                            state.linearGradientMask.isEnabled = true
                            state.linearGradientMask.invert.toggle()
                        } else {
                            state.radialGradientMask.isEnabled = true
                            state.radialGradientMask.invert.toggle()
                        }
                    }
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                        .padding(7)
                        .background(Circle().fill(Theme.surface))
                }
            }

            if !isLinear {
                ProSlider(
                    title: "Douceur (Feather radial)",
                    value: $viewModel.editState.radialGradientMask.feather,
                    range: 0.05...1.0,
                    defaultValue: 0.55,
                    unit: "%",
                    accent: Theme.aiPurple,
                    scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
            }

            localAdjustmentSliders(binding: adjBinding, prefix: isLinear ? "Lin." : "Rad.", autoMask: false)
        }
        .onChange(of: viewModel.editState.linearGradientMask) { _, _ in viewModel.scheduleRender() }
        .onChange(of: viewModel.editState.radialGradientMask) { _, _ in viewModel.scheduleRender() }
    }

    private func localAdjustmentSliders(binding: Binding<LocalMaskAdjustment>, prefix: String, autoMask: Bool) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ProSlider(
                    title: "Exposition (\(prefix))",
                    value: Binding(get: { binding.wrappedValue.exposure }, set: { binding.wrappedValue.exposure = $0 }),
                    range: -2...2, unit: " EV", accent: Theme.aiPurple, precision: 2, scaleDisplay: 1,
                    onEditingBegan: {
                        if autoMask { viewModel.ensureForegroundMaskIfNeeded() }
                        viewModel.beginInteractiveChange()
                    },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ProSlider(
                    title: "Contraste",
                    value: Binding(get: { binding.wrappedValue.contrast }, set: { binding.wrappedValue.contrast = $0 }),
                    range: -1...1, accent: Theme.aiPurple,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ProSlider(
                    title: "Température",
                    value: Binding(get: { binding.wrappedValue.temperature }, set: { binding.wrappedValue.temperature = $0 }),
                    range: -80...80, unit: "K", accent: Theme.rawAmber, scaleDisplay: 1,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ProSlider(
                    title: "Vibrance",
                    value: Binding(get: { binding.wrappedValue.vibrance }, set: { binding.wrappedValue.vibrance = $0 }),
                    range: -1...1, accent: Theme.aiPurple,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ProSlider(
                    title: "Saturation",
                    value: Binding(get: { binding.wrappedValue.saturation }, set: { binding.wrappedValue.saturation = $0 }),
                    range: -1...1, accent: Theme.aiPurple,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                ProSlider(
                    title: "Clarté / Flou doux",
                    value: Binding(get: { binding.wrappedValue.clarity }, set: { binding.wrappedValue.clarity = $0 }),
                    range: -1...1, accent: Theme.aiPurple,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
            }
        }
        .frame(maxHeight: 118)
    }

    // MARK: - Background Cutout + Studio Rim Outline & Drop Shadow

    private var backgroundSection: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 9) {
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
                                    .padding(.vertical, 7)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(isSelected ? Theme.aiPurple : Theme.surface))
                            }
                        }
                    }
                }

                if viewModel.editState.backgroundMode == .portraitBlur {
                    ProSlider(
                        title: "Intensité du flou IA",
                        value: $viewModel.editState.backgroundBlurRadius,
                        range: 2...60, defaultValue: 22, unit: "px", accent: Theme.aiPurple, scaleDisplay: 1,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                } else if viewModel.editState.backgroundMode == .customColor {
                    HStack(spacing: 10) {
                        Text("Fond").font(.system(size: 11, weight: .medium)).foregroundColor(Theme.textSecondary)
                        Spacer()
                        ForEach(OverlayItem.presetColors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 20, height: 20)
                                .overlay(Circle().stroke(viewModel.editState.backgroundColorHex == hex ? Theme.aiPurple : Color.white.opacity(0.25), lineWidth: 2))
                                .onTapGesture {
                                    viewModel.mutateState { $0.backgroundColorHex = hex }
                                }
                        }
                    }
                }

                if viewModel.editState.backgroundMode != .original {
                    ProSlider(
                        title: "Contour studio (sticker)",
                        value: $viewModel.editState.creativeStudio.subjectOutlineWidth,
                        range: 0...0.025, defaultValue: 0, unit: "%", accent: Theme.rawAmber, scaleDisplay: 100,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                    ProSlider(
                        title: "Ombre portée studio",
                        value: $viewModel.editState.creativeStudio.subjectDropShadow,
                        range: 0...1, defaultValue: 0, unit: "%", accent: Theme.aiPurple, scaleDisplay: 100,
                        onEditingBegan: { viewModel.beginInteractiveChange() },
                        onEditingEnded: { viewModel.endInteractiveChange() }
                    )
                }
            }
        }
        .frame(maxHeight: 150)
        .onChange(of: viewModel.editState.backgroundBlurRadius) { _, _ in viewModel.scheduleRender() }
        .onChange(of: viewModel.editState.creativeStudio) { _, _ in viewModel.scheduleRender() }
    }

    // MARK: - Retouch (Magic Eraser + Clone Stamp)

    private var retouchSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(RetouchSubMode.allCases) { mode in
                    let isSelected = viewModel.activeRetouchMode == mode
                    Button {
                        viewModel.activeRetouchMode = mode
                        viewModel.isRetouchBrushActive = true
                        if mode == .cloneStamp && viewModel.cloneSourcePoint == nil {
                            viewModel.isPickingCloneSource = true
                            viewModel.showToast("Maintiens et glisse pour viser la source")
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
                value: Binding(get: { Double(viewModel.retouchBrushSize) }, set: { viewModel.retouchBrushSize = CGFloat($0) }),
                range: 0.015...0.12, defaultValue: 0.045, unit: "%",
                accent: viewModel.activeRetouchMode == .cloneStamp ? Theme.rawAmber : Theme.aiPurple, scaleDisplay: 100
            )

            if viewModel.activeRetouchMode == .cloneStamp {
                HStack(spacing: 8) {
                    Button {
                        viewModel.isPickingCloneSource = true
                        viewModel.showToast("Vise la zone source avec la loupe")
                    } label: {
                        Label(viewModel.cloneSourcePoint == nil ? "Choisir source" : "Changer source", systemImage: "scope")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(viewModel.isPickingCloneSource ? Theme.rawAmber : Theme.surfaceElevated))
                    }
                    Spacer()
                    Button { viewModel.undoLastCloneStroke() } label: {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 12, weight: .semibold)).padding(7).background(Circle().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.cloneStrokes.isEmpty ? Theme.textMuted : Theme.textPrimary)
                    }
                    .disabled(viewModel.editState.cloneStrokes.isEmpty)
                    Button { viewModel.clearCloneStrokes() } label: {
                        Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).padding(7).background(Circle().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.cloneStrokes.isEmpty ? Theme.textMuted : Theme.danger)
                    }
                    .disabled(viewModel.editState.cloneStrokes.isEmpty)
                }
            } else {
                HStack(spacing: 10) {
                    Text("\(viewModel.editState.eraserStrokes.count) zone(s) gommée(s)").font(.system(size: 11)).foregroundColor(Theme.textSecondary)
                    Spacer()
                    Button { viewModel.undoLastEraserStroke() } label: {
                        Label("Annuler", systemImage: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.eraserStrokes.isEmpty ? Theme.textMuted : Theme.textPrimary)
                    }
                    .disabled(viewModel.editState.eraserStrokes.isEmpty)
                    Button { viewModel.clearEraserStrokes() } label: {
                        Label("Effacer", systemImage: "trash").font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(Theme.surface))
                            .foregroundColor(viewModel.editState.eraserStrokes.isEmpty ? Theme.textMuted : Theme.danger)
                    }
                    .disabled(viewModel.editState.eraserStrokes.isEmpty)
                }
            }
        }
    }

    // MARK: - Upscale 1x / 2x / 4x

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
                            Text(factor.label).font(.system(size: 16, weight: .bold, design: .rounded))
                            Text(factor.subtitle).font(.system(size: 10, weight: .medium))
                        }
                        .foregroundColor(isSelected ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? Theme.aiPurple : Theme.surface))
                    }
                }
            }

            if viewModel.editState.upscaleFactor != .none {
                ProSlider(
                    title: "Récupération des bords (sans halo)",
                    value: $viewModel.editState.upscaleEdgeRecovery,
                    range: 0...1, defaultValue: 0.45, unit: "%", accent: Theme.aiPurple, scaleDisplay: 100,
                    onEditingBegan: { viewModel.beginInteractiveChange() },
                    onEditingEnded: { viewModel.endInteractiveChange() }
                )
                .onChange(of: viewModel.editState.upscaleEdgeRecovery) { _, _ in viewModel.scheduleRender() }
            }

            HStack {
                Text("Sortie sans perte estimée :").font(.system(size: 11)).foregroundColor(Theme.textSecondary)
                Spacer()
                Text("\(Int(projected.width)) × \(Int(projected.height)) px")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(viewModel.editState.upscaleFactor == .none ? Theme.textPrimary : Theme.aiPurple)
            }
        }
    }
}
