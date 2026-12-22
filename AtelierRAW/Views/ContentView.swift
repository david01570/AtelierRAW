import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var viewModel = PhotoEditorViewModel()
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedAspect: CropAspectPreset = .free

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if viewModel.hasImage {
                editorWorkspace
            } else {
                WelcomeEmptyView(
                    selectedPhotoItem: $selectedPhotoItem,
                    onOpenFiles: { viewModel.showDocumentPicker = true },
                    onOpenDemo: { viewModel.loadSampleImage() }
                )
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
                                .fill(Color.black.opacity(0.82))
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
        .sheet(isPresented: $viewModel.showExportSheet) {
            ExportSheet(viewModel: viewModel)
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
        .alert("AtelierRAW", isPresented: $viewModel.isShowingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "Une erreur est survenue.")
        }
    }

    // MARK: - Lightroom/Photoshop Workspace

    private var editorWorkspace: some View {
        VStack(spacing: 0) {
            topToolbar
                .background(Theme.panel)

            Divider().background(Theme.divider)

            ZoomableCanvasView(viewModel: viewModel, selectedAspect: selectedAspect)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)

            Divider().background(Theme.divider)

            // Active expandable inspector panel
            activePanelView
                .padding(.top, 10)
                .background(Theme.panel)

            Divider().background(Theme.divider)

            // Bottom tool dock
            bottomDock
                .background(Theme.background)
        }
    }

    private var topToolbar: some View {
        HStack(spacing: 10) {
            // Import menu (Photos / Files RAW / Demo)
            Menu {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images, photoLibrary: .shared()) {
                    Label("Depuis Photos", systemImage: "photo")
                }
                Button {
                    viewModel.showDocumentPicker = true
                } label: {
                    Label("RAW / DNG / TIFF (Fichiers)", systemImage: "folder")
                }
                Divider()
                Button {
                    viewModel.loadSampleImage()
                } label: {
                    Label("Image studio démo", systemImage: "sparkles")
                }
                Divider()
                Button(role: .destructive) {
                    viewModel.resetAll()
                } label: {
                    Label("Tout réinitialiser", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Image(systemName: "plus.square")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 34, height: 34)
            }

            // Undo / Redo
            HStack(spacing: 2) {
                Button {
                    viewModel.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(viewModel.canUndo ? Theme.textPrimary : Theme.textMuted)
                        .frame(width: 32, height: 32)
                }
                .disabled(!viewModel.canUndo)

                Button {
                    viewModel.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(viewModel.canRedo ? Theme.textPrimary : Theme.textMuted)
                        .frame(width: 32, height: 32)
                }
                .disabled(!viewModel.canRedo)
            }

            Spacer()

            // Histogram toggle
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    viewModel.showHistogram.toggle()
                }
            } label: {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(viewModel.showHistogram ? Theme.accent : Theme.textSecondary)
                    .frame(width: 32, height: 32)
            }

            // Split Before / After slider toggle
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    viewModel.isSplitCompareMode.toggle()
                }
            } label: {
                Image(systemName: "square.split.2x1")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(viewModel.isSplitCompareMode ? Theme.rawAmber : Theme.textSecondary)
                    .frame(width: 30, height: 32)
            }

            // Hold to peek original (Before)
            Image(systemName: viewModel.isComparing ? "eye.fill" : "eye")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(viewModel.isComparing ? Theme.rawAmber : Theme.textSecondary)
                .frame(width: 30, height: 32)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in viewModel.isComparing = true }
                        .onEnded { _ in viewModel.isComparing = false }
                )

            // EXIF / RAW Info
            Button {
                viewModel.showMetadataSheet = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 30, height: 32)
            }

            // Export button
            Button {
                viewModel.showExportSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .bold))
                    Text("Export")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.accent))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var activePanelView: some View {
        switch viewModel.activeTool {
        case .presets:
            PresetsPanel(viewModel: viewModel)
        case .adjust:
            AdjustmentsPanel(viewModel: viewModel)
        case .crop:
            CropTransformPanel(viewModel: viewModel, selectedAspect: $selectedAspect)
        case .ai:
            AIToolsPanel(viewModel: viewModel)
        case .layers:
            OverlaysPanel(viewModel: viewModel)
        }
    }

    private var bottomDock: some View {
        HStack(spacing: 0) {
            ForEach(EditorTool.allCases) { tool in
                let isSelected = viewModel.activeTool == tool
                Button {
                    let wasCrop = (viewModel.activeTool == .crop)
                    let isCrop = (tool == .crop)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.activeTool = tool
                        viewModel.isDrawingActive = (tool == .layers && viewModel.activeLayerTab == .draw)
                        viewModel.isEraserBrushActive = (tool == .ai && viewModel.activeAITab == .eraser)
                        if tool != .layers {
                            viewModel.selectedOverlayID = nil
                        }
                    }
                    if wasCrop != isCrop {
                        viewModel.scheduleRender(immediate: true)
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 17, weight: isSelected ? .bold : .medium))
                        Text(tool.title)
                            .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                    }
                    .foregroundColor(isSelected ? (tool == .ai ? Theme.aiPurple : Theme.accent) : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        VStack {
                            if isSelected {
                                Capsule()
                                    .fill(tool == .ai ? Theme.aiPurple : Theme.accent)
                                    .frame(width: 24, height: 2.5)
                            } else {
                                Color.clear.frame(height: 2.5)
                            }
                            Spacer()
                        }
                    )
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 4)
    }
}
