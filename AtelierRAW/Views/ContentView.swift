import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var viewModel = PhotoEditorViewModel()
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedAspect: CropAspectPreset = .free

    private var isPadLayout: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if viewModel.hasImage {
                if viewModel.isFullscreenFocus {
                    fullscreenWorkspace
                } else if isPadLayout {
                    iPadWorkspace
                } else {
                    iPhoneWorkspace
                }
            } else {
                WelcomeEmptyView(
                    selectedPhotoItem: $selectedPhotoItem,
                    recentProjects: viewModel.recentProjects,
                    onOpenFiles: { viewModel.showDocumentPicker = true },
                    onOpenDemo: { viewModel.loadSampleImage() },
                    onReopenProject: { entry in viewModel.reopenProject(entry) },
                    onDeleteProject: { id in viewModel.deleteProject(id) }
                )
            }

            // Hidden iPad / hardware keyboard shortcuts
            if viewModel.hasImage {
                keyboardShortcutHooks
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .allowsHitTesting(false)
            }

            // Processing HUD overlay
            if viewModel.isProcessing {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                            .tint(Theme.accent)
                        if let msg = viewModel.processingMessage {
                            Text(msg)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.textPrimary)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Theme.panel.opacity(0.95))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.12), lineWidth: 0.7))
                    )
                }
                .transition(.opacity)
            }

            // Toast notification banner
            if let toast = viewModel.toastMessage {
                VStack {
                    Text(toast)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.84))
                                .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.6))
                        )
                        .padding(.top, 58)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.isProcessing)
        .animation(.easeInOut(duration: 0.2), value: viewModel.toastMessage)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isFullscreenFocus)
        .onChange(of: selectedPhotoItem) { _, newItem in
            viewModel.loadFromPhotosPicker(newItem)
            selectedPhotoItem = nil
        }
        .sheet(isPresented: $viewModel.showDocumentPicker) {
            DocumentPicker(
                onPick: { url in
                    viewModel.showDocumentPicker = false
                    viewModel.loadFromFileURL(url)
                },
                onCancel: {
                    viewModel.showDocumentPicker = false
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $viewModel.showLUTPicker) {
            LUTDocumentPicker(
                onPick: { url in
                    viewModel.showLUTPicker = false
                    viewModel.importCubeLUT(from: url)
                },
                onCancel: {
                    viewModel.showLUTPicker = false
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $viewModel.showExportSheet) {
            ExportSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showBatchExportSheet) {
            BatchExportSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showSnapshotsSheet) {
            SnapshotsPaletteSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showMetadataSheet) {
            if let doc = viewModel.asset?.document {
                MetadataSheet(
                    document: doc,
                    projectedSize: viewModel.projectedOutputSize,
                    upscaleFactor: viewModel.editState.upscaleFactor
                )
            }
        }
        .alert("Texte du calque", isPresented: $viewModel.showAddTextSheet) {
            TextField("Saisir un texte…", text: $viewModel.editingTextDraft)
            Button("Annuler", role: .cancel) {}
            Button("Valider") {
                viewModel.commitTextOverlay()
            }
        } message: {
            Text("Le texte pourra être déplacé, pivoté et stylisé sur la photo.")
        }
        .alert("Sauvegarder le preset", isPresented: $viewModel.showSavePresetAlert) {
            TextField("Nom du preset…", text: $viewModel.presetNameDraft)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") {
                viewModel.saveCurrentAsCustomPreset()
            }
        } message: {
            Text("Enregistre les réglages couleur, courbes, HSL, Color Grading, halation et effets.")
        }
        .alert("AtelierRAW", isPresented: $viewModel.isShowingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "Une erreur est survenue.")
        }
    }

    // MARK: - Hardware Keyboard Shortcuts (iPad Pro)

    private var keyboardShortcutHooks: some View {
        ZStack {
            Button("") { viewModel.undo() }
                .keyboardShortcut("z", modifiers: .command)
            Button("") { viewModel.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { viewModel.saveCurrentProject() }
                .keyboardShortcut("s", modifiers: .command)
            Button("") { viewModel.showExportSheet = true }
                .keyboardShortcut("e", modifiers: .command)
            Button("") { viewModel.isFullscreenFocus.toggle() }
                .keyboardShortcut("f", modifiers: .command)
            Button("") { viewModel.runAutoUltraHD() }
                .keyboardShortcut("u", modifiers: .command)
            Button("") { viewModel.isComparing.toggle() }
                .keyboardShortcut(.space, modifiers: [])
        }
    }

    // MARK: - Fullscreen Focus Preview Mode

    private var fullscreenWorkspace: some View {
        ZStack(alignment: .topTrailing) {
            ZoomableCanvasView(viewModel: viewModel, selectedAspect: selectedAspect)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .onTapGesture {
                    viewModel.isFullscreenFocus = false
                }

            Button {
                viewModel.isFullscreenFocus = false
            } label: {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(Circle().fill(Color.black.opacity(0.68)))
                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.7))
            }
            .padding(16)
        }
    }

    // MARK: - iPhone Vertical Workspace

    private var iPhoneWorkspace: some View {
        VStack(spacing: 0) {
            topToolbar
                .background(Theme.panel)

            Divider().background(Theme.divider)

            ZoomableCanvasView(viewModel: viewModel, selectedAspect: selectedAspect)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)

            Divider().background(Theme.divider)

            activePanelView
                .padding(.top, 10)
                .background(Theme.panel)

            Divider().background(Theme.divider)

            toolDock
                .background(Theme.background)
        }
    }

    // MARK: - iPad Side-Inspector Workspace (Lightroom Desktop style)

    private var iPadWorkspace: some View {
        VStack(spacing: 0) {
            topToolbar
                .background(Theme.panel)

            Divider().background(Theme.divider)

            HStack(spacing: 0) {
                ZoomableCanvasView(viewModel: viewModel, selectedAspect: selectedAspect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.background)

                Divider().background(Theme.divider)

                VStack(spacing: 0) {
                    toolDock
                        .background(Theme.background)

                    Divider().background(Theme.divider)

                    ScrollView(.vertical, showsIndicators: false) {
                        activePanelView
                            .padding(.top, 12)
                            .padding(.bottom, 18)
                    }
                    .frame(maxHeight: .infinity)
                    .background(Theme.panel)
                }
                .frame(width: 364)
            }
        }
    }

    // MARK: - Shared Toolbar

    private var topToolbar: some View {
        HStack(spacing: 4) {
            // Import / Project / Workflow menu
            Menu {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images, photoLibrary: .shared()) {
                    Label("Depuis Photos", systemImage: "photo")
                }
                Button { viewModel.showDocumentPicker = true } label: {
                    Label("RAW / DNG / TIFF (Fichiers)", systemImage: "folder")
                }
                Button { viewModel.showLUTPicker = true } label: {
                    Label("Importer une LUT .cube", systemImage: "cube.transparent")
                }
                Button { viewModel.runSmartAutoPerfect() } label: {
                    Label("Auto Parfait (analyse complète)", systemImage: "sparkles")
                }
                Button { viewModel.runAutoUltraHD() } label: {
                    Label("Auto Ultra-HD 2×", systemImage: "wand.and.sparkles")
                }
                Button { viewModel.showSnapshotsSheet = true } label: {
                    Label("Variantes (Snapshots) & Palette", systemImage: "paintpalette")
                }
                Divider()
                Button { viewModel.copyCurrentLook() } label: {
                    Label("Copier les réglages", systemImage: "doc.on.doc")
                }
                Button { viewModel.pasteCopiedLook() } label: {
                    Label("Coller les réglages", systemImage: "doc.on.clipboard")
                }
                .disabled(viewModel.copiedLookState == nil)
                Button { viewModel.showBatchExportSheet = true } label: {
                    Label("Export par lot (multi-photos)", systemImage: "photo.stack")
                }
                Divider()
                Button { viewModel.saveCurrentProject() } label: {
                    Label("Sauvegarder le projet", systemImage: "square.and.arrow.down.on.square")
                }
                Toggle("Auto-sauvegarde", isOn: $viewModel.autoSaveEnabled)
                Button { viewModel.showMetadataSheet = true } label: {
                    Label("Infos EXIF / RAW", systemImage: "info.circle")
                }
                Button { viewModel.loadSampleImage() } label: {
                    Label("Image studio démo", systemImage: "sparkles")
                }
                Button {
                    viewModel.autoSaveIfNeeded()
                    viewModel.asset = nil
                } label: {
                    Label("Retour accueil / Projets", systemImage: "house")
                }
                Divider()
                Button(role: .destructive) { viewModel.resetAll() } label: {
                    Label("Tout réinitialiser", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 28, height: 32)
            }

            // Undo / Redo
            Button { viewModel.undo() } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.canUndo ? Theme.textPrimary : Theme.textMuted)
                    .frame(width: 26, height: 32)
            }
            .disabled(!viewModel.canUndo)

            Button { viewModel.redo() } label: {
                Image(systemName: "arrow.uturn.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.canRedo ? Theme.textPrimary : Theme.textMuted)
                    .frame(width: 26, height: 32)
            }
            .disabled(!viewModel.canRedo)

            Spacer()

            // Quick Smart Auto Parfait button
            Button {
                viewModel.runSmartAutoPerfect()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .bold))
                    Text("Auto")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                .foregroundColor(viewModel.smartAutoReport != nil ? .white : Theme.aiPurple)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(viewModel.smartAutoReport != nil ? Theme.aiPurple : Theme.aiPurple.opacity(0.16))
                )
            }

            // Snapshots & Palette sheet button
            Button {
                viewModel.showSnapshotsSheet = true
            } label: {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.editState.showPaletteBanner ? Theme.rawAmber : Theme.textSecondary)
                    .frame(width: 26, height: 32)
            }

            // Zebra clipping toggle
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    viewModel.showClippingOverlay.toggle()
                }
                viewModel.scheduleRender(immediate: true)
            } label: {
                Image(systemName: "sun.max.trianglebadge.exclamationmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.showClippingOverlay ? Theme.danger : Theme.textSecondary)
                    .frame(width: 26, height: 32)
            }

            // Histogram toggle
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    viewModel.showHistogram.toggle()
                }
            } label: {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.showHistogram ? Theme.accent : Theme.textSecondary)
                    .frame(width: 26, height: 32)
            }

            // Before / After compare mode cycler (Off → Split → Side-by-Side)
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    viewModel.cycleCompareMode()
                }
            } label: {
                Image(systemName: viewModel.compareMode == .sideBySide ? "rectangle.split.2x1.fill" : "square.split.2x1")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(viewModel.compareMode != .off ? Theme.rawAmber : Theme.textSecondary)
                    .frame(width: 26, height: 32)
            }

            // Hold to peek original (Before)
            Image(systemName: viewModel.isComparing ? "eye.fill" : "eye")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(viewModel.isComparing ? Theme.rawAmber : Theme.textSecondary)
                .frame(width: 26, height: 32)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in viewModel.isComparing = true }
                        .onEnded { _ in viewModel.isComparing = false }
                )

            // Fullscreen Focus mode toggle
            Button {
                viewModel.isFullscreenFocus = true
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 24, height: 32)
            }

            // Export button
            Button {
                viewModel.showExportSheet = true
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 11, weight: .bold))
                    Text("Export")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent))
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var activePanelView: some View {
        switch viewModel.activeTool {
        case .presets:
            PresetsPanel(viewModel: viewModel)
        case .adjust:
            AdjustmentsPanel(viewModel: viewModel)
        case .colorPro:
            ColorGradingPanel(viewModel: viewModel)
        case .crop:
            CropTransformPanel(viewModel: viewModel, selectedAspect: $selectedAspect)
        case .ai:
            AIToolsPanel(viewModel: viewModel)
        case .layers:
            OverlaysPanel(viewModel: viewModel)
        }
    }

    private var toolDock: some View {
        HStack(spacing: 0) {
            ForEach(EditorTool.allCases) { tool in
                let isSelected = viewModel.activeTool == tool
                let activeColor: Color = (tool == .ai) ? Theme.aiPurple : (tool == .colorPro ? Theme.rawAmber : Theme.accent)
                Button {
                    let wasCrop = (viewModel.activeTool == .crop)
                    let isCrop = (tool == .crop)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.activeTool = tool
                        viewModel.isDrawingActive = (tool == .layers && viewModel.activeLayerTab == .draw)
                        viewModel.isRetouchBrushActive = (tool == .ai && viewModel.activeAITab == .retouch)
                        if tool != .layers {
                            viewModel.selectedOverlayID = nil
                        }
                    }
                    if wasCrop != isCrop {
                        viewModel.scheduleRender(immediate: true)
                    } else {
                        viewModel.scheduleRender()
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 16, weight: isSelected ? .bold : .medium))
                        Text(tool.title)
                            .font(.system(size: 9, weight: isSelected ? .bold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundColor(isSelected ? activeColor : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        VStack {
                            if isSelected {
                                Capsule()
                                    .fill(activeColor)
                                    .frame(width: 22, height: 2.5)
                            } else {
                                Color.clear.frame(height: 2.5)
                            }
                            Spacer()
                        }
                    )
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }
}
