import SwiftUI
import PhotosUI
import Photos
import PencilKit
import CoreImage
import UniformTypeIdentifiers

@MainActor
final class PhotoEditorViewModel: ObservableObject {
    // MARK: - Core Engines
    let processor = ImageProcessor()

    // MARK: - Document & Images
    @Published var asset: LoadedImageAsset?
    @Published var originalPreviewImage: UIImage?
    @Published var renderedPreviewImage: UIImage?
    @Published var clippingOverlayImage: UIImage?
    @Published var histogram: HistogramData = .empty
    @Published var presetThumbnails: [String: UIImage] = [:]

    // MARK: - Persistent Stores (v2.0)
    @Published var customPresets: [CustomPreset] = PresetStore.load()
    @Published var recentProjects: [SavedProjectEntry] = ProjectStore.loadIndex()
    @Published var currentProjectID: UUID?
    @Published var activeLUT: ParsedCubeLUT?

    // MARK: - Non-Destructive State & History
    @Published var editState = EditState()
    @Published var drawing = PKDrawing()
    var drawingCanvasSize: CGSize = .zero

    @Published private(set) var undoStack: [EditState] = []
    @Published private(set) var redoStack: [EditState] = []
    private let maxHistoryDepth = 40

    // MARK: - Active Tool & UI State
    @Published var activeTool: EditorTool = .adjust
    @Published var activeAdjustCategory: AdjustmentCategory = .light
    @Published var activeProColorTab: ProColorTab = .curves
    @Published var activeAITab: AIToolTab = .enhance
    @Published var activeLayerTab: LayerSubTool = .draw
    @Published var activeLocalMaskTarget: LocalMaskTarget = .subject
    @Published var activeGradientKind: GradientMaskKind = .linear
    @Published var showGradientMaskOverlay = false
    @Published var activeRetouchMode: RetouchSubMode = .eraser

    @Published var showHistogram = true
    @Published var showClippingOverlay = false
    @Published var isComparing = false
    @Published var compareSplit: CGFloat = 0.5
    @Published var compareMode: CompareDisplayMode = .off
    @Published var isFullscreenFocus = false
    @Published var autoSaveEnabled = true
    @Published var isInteracting = false

    @Published var isDrawingActive = false
    @Published var isRetouchBrushActive = false
    @Published var retouchBrushSize: CGFloat = 0.045
    @Published var cloneSourcePoint: CGPoint?
    @Published var isPickingCloneSource = false
    @Published var selectedOverlayID: UUID?

    // MARK: - Double Exposure, Clipboard Look, Snapshots & Palette (v3/v4)
    @Published var doubleExposureImage: CIImage?
    @Published var doubleExposureName: String?
    @Published var copiedLookState: EditState?
    @Published var snapshots: [SnapshotEntry] = []
    @Published var extractedPalette: [PaletteSwatch] = []
    @Published var smartAutoReport: SmartAutoReport?
    @Published var detectedFaceCount: Int = 0

    // MARK: - Sheets & Alerts
    @Published var showDocumentPicker = false
    @Published var showLUTPicker = false
    @Published var showExportSheet = false
    @Published var showBatchExportSheet = false
    @Published var showSnapshotsSheet = false
    @Published var showMetadataSheet = false
    @Published var showAddTextSheet = false
    @Published var showSavePresetAlert = false
    @Published var presetNameDraft = ""
    @Published var editingTextDraft = ""
    @Published var editingTextID: UUID?

    // MARK: - Status & Progress
    @Published var isProcessing = false
    @Published var processingMessage: String?
    @Published var toastMessage: String?
    @Published var errorMessage: String?
    @Published var isShowingError = false

    // MARK: - AI Cache
    private var foregroundMask: CIImage?
    private var detectedFaces: [CGRect] = []
    private var didScanFaces = false
    private var renderTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var stateBeforeGesture: EditState?

    var hasImage: Bool { asset != nil }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var isRAWDocument: Bool { asset?.document.isRAW ?? false }
    var hasForegroundMask: Bool { foregroundMask != nil }

    var projectedOutputSize: CGSize {
        guard let doc = asset?.document else { return .zero }
        let base = doc.pixelSize
        let turns = ((editState.quarterTurns % 4) + 4) % 4
        let oriented = (turns % 2 == 1) ? CGSize(width: base.height, height: base.width) : base
        let cropped = CGSize(
            width: round(oriented.width * editState.cropRect.width),
            height: round(oriented.height * editState.cropRect.height)
        )
        return UpscalerEngine.projectedSize(for: cropped, factor: editState.upscaleFactor)
    }

    // MARK: - Loading Images & Recent Projects

    func loadFromPhotosPicker(_ item: PhotosPickerItem?) {
        guard let item else { return }
        setBusy(true, message: "Chargement de la photo…")
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw RawLoaderError.unreadableImage
                }
                let typeHint = item.supportedContentTypes.first?.identifier
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try RawLoader.load(
                        data: data,
                        fileName: "Photo.\(ext)",
                        fileExtension: ext,
                        typeHint: typeHint
                    )
                }.value
                applyLoadedAsset(loaded, initialState: EditState(), projectID: nil)
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func loadFromFileURL(_ url: URL) {
        setBusy(true, message: "Décodage \(url.pathExtension.uppercased())…")
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    return try RawLoader.load(from: url)
                }.value
                applyLoadedAsset(loaded, initialState: EditState(), projectID: nil)
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func loadSampleImage() {
        setBusy(true, message: "Création de l'image studio…")
        Task {
            let demo = SampleImageGenerator.makeDemoImage()
            let loaded = RawLoader.makeFromUIImage(demo, name: "Lac_Alpin_Demo.png")
            applyLoadedAsset(loaded, initialState: EditState(), projectID: nil)
            setBusy(false)
            showToast("Photo démo chargée · teste tous les outils")
        }
    }

    func reopenProject(_ entry: SavedProjectEntry) {
        let url = ProjectStore.imageURL(for: entry)
        setBusy(true, message: "Ouverture du projet…")
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try RawLoader.load(from: url)
                }.value
                applyLoadedAsset(loaded, initialState: entry.editState, projectID: entry.id)
                if let lutRef = entry.editState.activeLUT {
                    let lutURL = ProjectStore.lutURL(for: lutRef)
                    self.activeLUT = try? CubeLUTParser.parse(from: lutURL)
                }
                showToast("Projet « \(entry.name) » repris")
            } catch {
                showError("Impossible de rouvrir ce projet : \(error.localizedDescription)")
            }
            setBusy(false)
        }
    }

    func saveCurrentProject() {
        guard let asset else { return }
        let dataToSave: Data?
        let ext: String
        if let rawData = asset.sourceData {
            dataToSave = rawData
            ext = (asset.document.fileName as NSString).pathExtension
        } else if let preview = originalPreviewImage, let png = preview.pngData() {
            dataToSave = png
            ext = "png"
        } else {
            dataToSave = nil
            ext = "jpg"
        }
        guard let data = dataToSave else { return }

        let saved = ProjectStore.saveProject(
            id: currentProjectID,
            name: (asset.document.fileName as NSString).deletingPathExtension,
            sourceData: data,
            fileExtension: ext.isEmpty ? "png" : ext,
            formatLabel: asset.document.formatLabel,
            isRAW: asset.document.isRAW,
            thumbnail: renderedPreviewImage ?? originalPreviewImage,
            editState: editState
        )
        if let saved {
            currentProjectID = saved.id
            recentProjects = ProjectStore.loadIndex()
            showToast("Projet sauvegardé localement")
        } else {
            showError("Impossible d'enregistrer le projet.")
        }
    }

    func deleteProject(_ id: UUID) {
        ProjectStore.deleteProject(id)
        recentProjects = ProjectStore.loadIndex()
        if currentProjectID == id {
            currentProjectID = nil
        }
    }

    private func applyLoadedAsset(_ loaded: LoadedImageAsset, initialState: EditState, projectID: UUID?) {
        self.asset = loaded
        self.editState = initialState
        self.currentProjectID = projectID
        self.drawing = PKDrawing()
        self.foregroundMask = nil
        self.detectedFaces = []
        self.didScanFaces = false
        self.detectedFaceCount = 0
        self.snapshots.removeAll()
        self.smartAutoReport = nil
        self.activeLUT = nil
        self.undoStack.removeAll()
        self.redoStack.removeAll()
        self.selectedOverlayID = nil
        self.cloneSourcePoint = nil
        self.isPickingCloneSource = false
        self.isDrawingActive = false
        self.isRetouchBrushActive = false
        self.activeAdjustCategory = loaded.document.isRAW ? .raw : .light

        let baseline = processor.buildPipelineImage(
            asset: loaded,
            state: EditState(),
            foregroundMask: nil,
            activeLUT: nil,
            isPreview: true,
            maxPreviewDimension: 1400
        )
        self.originalPreviewImage = processor.renderUIImage(from: baseline)
        self.renderedPreviewImage = self.originalPreviewImage

        generatePresetThumbnails(for: loaded)
        scheduleRender(immediate: true)
    }

    private func generatePresetThumbnails(for loaded: LoadedImageAsset) {
        let base = loaded.baseCIImage
        let proc = self.processor
        Task.detached(priority: .utility) {
            var map: [String: UIImage] = [:]
            for preset in FilterPreset.all {
                if let thumb = proc.renderPresetThumbnail(source: base, preset: preset, maxSide: 140) {
                    map[preset.id] = thumb
                }
            }
            await MainActor.run {
                self.presetThumbnails = map
            }
        }
    }

    // MARK: - Custom Presets & .cube LUTs

    func saveCurrentAsCustomPreset() {
        let trimmed = presetNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Preset \(customPresets.count + 1)" : trimmed
        let look = PresetStore.sanitizedLook(from: editState)
        let preset = CustomPreset(name: finalName, state: look)
        customPresets.insert(preset, at: 0)
        PresetStore.save(customPresets)
        presetNameDraft = ""
        showToast("Preset « \(finalName) » sauvegardé")
    }

    func applyCustomPreset(_ preset: CustomPreset) {
        mutateState { state in
            let look = preset.state
            state.exposure = look.exposure
            state.contrast = look.contrast
            state.highlights = look.highlights
            state.shadows = look.shadows
            state.whites = look.whites
            state.blacks = look.blacks
            state.brightness = look.brightness
            state.gamma = look.gamma
            state.temperature = look.temperature
            state.tint = look.tint
            state.vibrance = look.vibrance
            state.saturation = look.saturation
            state.hue = look.hue
            state.blackAndWhite = look.blackAndWhite
            state.toneCurves = look.toneCurves
            state.hslMixer = look.hslMixer
            state.colorGrading = look.colorGrading
            state.sharpness = look.sharpness
            state.clarity = look.clarity
            state.noiseReduction = look.noiseReduction
            state.vignette = look.vignette
            state.grain = look.grain
            state.fade = look.fade
            state.bloom = look.bloom
            state.selectedPresetID = look.selectedPresetID
            state.presetIntensity = look.presetIntensity
        }
        if let lutRef = preset.state.activeLUT {
            let url = ProjectStore.lutURL(for: lutRef)
            if let parsed = try? CubeLUTParser.parse(from: url) {
                activeLUT = parsed
                editState.activeLUT = lutRef
            }
        }
        scheduleRender(immediate: true)
        showToast("Preset « \(preset.name) » appliqué")
    }

    func deleteCustomPreset(_ id: UUID) {
        customPresets.removeAll { $0.id == id }
        PresetStore.save(customPresets)
    }

    func importCubeLUT(from url: URL) {
        setBusy(true, message: "Chargement LUT .cube…")
        Task {
            do {
                let ref = try ProjectStore.storeLUT(from: url)
                let storedURL = ProjectStore.lutURL(for: ref)
                let parsed = try await Task.detached(priority: .userInitiated) {
                    try CubeLUTParser.parse(from: storedURL)
                }.value
                self.activeLUT = parsed
                self.mutateState { $0.activeLUT = ref }
                self.showToast("LUT « \(parsed.name) » (\(parsed.dimension)³) chargée")
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func clearLUT() {
        activeLUT = nil
        mutateState { $0.activeLUT = nil }
        showToast("LUT retirée")
    }

    // MARK: - History & Mutations

    func beginInteractiveChange() {
        isInteracting = true
        if stateBeforeGesture == nil {
            stateBeforeGesture = editState
        }
    }

    func endInteractiveChange() {
        isInteracting = false
        guard let before = stateBeforeGesture else { return }
        stateBeforeGesture = nil
        if before != editState {
            pushUndo(before)
        }
        // Re-render at full 32^3 precision when gesture completes
        scheduleRender(immediate: true)
    }

    func mutateState(recordHistory: Bool = true, _ update: (inout EditState) -> Void) {
        let previous = editState
        update(&editState)
        if recordHistory && previous != editState {
            pushUndo(previous)
        }
        scheduleRender()
    }

    private func pushUndo(_ snapshot: EditState) {
        undoStack.append(snapshot)
        if undoStack.count > maxHistoryDepth {
            undoStack.removeFirst(undoStack.count - maxHistoryDepth)
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(editState)
        editState = previous
        scheduleRender(immediate: true)
        showToast("Annulé")
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(editState)
        editState = next
        scheduleRender(immediate: true)
        showToast("Rétabli")
    }

    func resetAll() {
        guard editState.isModified || !drawing.strokes.isEmpty else { return }
        pushUndo(editState)
        editState = EditState()
        drawing = PKDrawing()
        activeLUT = nil
        smartAutoReport = nil
        selectedOverlayID = nil
        cloneSourcePoint = nil
        scheduleRender(immediate: true)
        showToast("Réglages réinitialisés")
    }

    func resetAdjustments() {
        pushUndo(editState)
        editState.resetAdjustmentsOnly()
        smartAutoReport = nil
        scheduleRender(immediate: true)
        showToast("Couleurs & lumière réinitialisées")
    }

    func resetProColor() {
        pushUndo(editState)
        editState.resetProColor()
        activeLUT = nil
        scheduleRender(immediate: true)
        showToast("Courbes, HSL & LUT réinitialisés")
    }

    // MARK: - Live Preview Rendering

    func scheduleRender(immediate: Bool = false) {
        guard let asset else { return }
        let stateSnapshot = editState
        let maskSnapshot = foregroundMask
        let facesSnapshot = detectedFaces
        let lutSnapshot = activeLUT
        let doubleExpSnapshot = doubleExposureImage
        let interactiveSnapshot = isInteracting
        let proofKind: GradientMaskKind? = (showGradientMaskOverlay && activeTool == .ai && activeAITab == .gradients)
            ? activeGradientKind
            : nil
        let shouldApplyCrop = (activeTool != .crop)
        let computeClipping = showClippingOverlay
        let proc = processor

        renderTask?.cancel()
        renderTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 16_000_000)
                if Task.isCancelled { return }
            }

            let output = await Task.detached(priority: .userInitiated) { () -> (UIImage?, HistogramData, UIImage?, [PaletteSwatch]?) in
                let ci = proc.buildPipelineImage(
                    asset: asset,
                    state: stateSnapshot,
                    foregroundMask: maskSnapshot,
                    detectedFaces: facesSnapshot,
                    activeLUT: lutSnapshot,
                    doubleExposureImage: doubleExpSnapshot,
                    proofGradientMask: proofKind,
                    isPreview: true,
                    isInteractive: interactiveSnapshot,
                    maxPreviewDimension: 1400,
                    applyCrop: shouldApplyCrop
                )
                let ui = proc.renderUIImage(from: ci)
                let hist = HistogramEngine.compute(from: ci, context: proc.context)
                let zebra = (computeClipping && ui != nil) ? RetouchEngine.renderClippingOverlay(from: ui!) : nil
                let palette = (!interactiveSnapshot && ui != nil) ? ColorPaletteEngine.extractPalette(from: ui!, count: 5) : nil
                return (ui, hist, zebra, palette)
            }.value

            if Task.isCancelled { return }
            if let img = output.0 {
                self.renderedPreviewImage = img
            }
            self.histogram = output.1
            self.clippingOverlayImage = output.2
            if let pal = output.3 {
                self.extractedPalette = pal
            }
        }
    }

    // MARK: - AI Tools, Local Masks & Clone Stamp

    func runAutoEnhance() {
        guard let asset else { return }
        setBusy(true, message: "Analyse IA de la lumière…")
        let current = editState
        let mask = foregroundMask
        let lut = activeLUT
        let proc = processor

        Task {
            let enhanced = await Task.detached(priority: .userInitiated) { () -> EditState in
                let preview = proc.buildPipelineImage(
                    asset: asset,
                    state: current,
                    foregroundMask: mask,
                    activeLUT: lut,
                    isPreview: true,
                    maxPreviewDimension: 640
                )
                return AIEngine.computeAutoEnhance(for: preview, current: current)
            }.value

            pushUndo(editState)
            editState = enhanced
            setBusy(false)
            scheduleRender(immediate: true)
            showToast("Amélioration IA appliquée")
        }
    }

    func ensureForegroundMaskIfNeeded() {
        guard let asset, foregroundMask == nil else { return }
        setBusy(true, message: "Détourage IA du sujet (Vision)…")
        let proc = processor
        let baseCI = asset.baseCIImage
        Task {
            do {
                let mask = try await Task.detached(priority: .userInitiated) {
                    try AIEngine.generateForegroundMask(for: baseCI, context: proc.context)
                }.value
                self.foregroundMask = mask
                self.scheduleRender(immediate: true)
                self.showToast("Masque Sujet / Fond prêt")
            } catch {
                self.showError(error.localizedDescription)
            }
            self.setBusy(false)
        }
    }

    func selectBackgroundMode(_ mode: BackgroundReplacementMode) {
        guard let asset else { return }
        if mode == .original {
            mutateState { $0.backgroundMode = .original }
            return
        }
        if foregroundMask != nil {
            mutateState { $0.backgroundMode = mode }
            return
        }

        setBusy(true, message: "Détourage IA du sujet (Vision)…")
        let proc = processor
        let baseCI = asset.baseCIImage

        Task {
            do {
                let mask = try await Task.detached(priority: .userInitiated) {
                    try AIEngine.generateForegroundMask(for: baseCI, context: proc.context)
                }.value
                self.foregroundMask = mask
                self.mutateState { $0.backgroundMode = mode }
                self.showToast("Sujet isolé par Vision IA")
            } catch {
                self.showError(error.localizedDescription)
            }
            self.setBusy(false)
        }
    }

    func addEraserStroke(_ stroke: EraserStroke) {
        guard !stroke.points.isEmpty else { return }
        mutateState { $0.eraserStrokes.append(stroke) }
    }

    func undoLastEraserStroke() {
        guard !editState.eraserStrokes.isEmpty else { return }
        mutateState { _ = $0.eraserStrokes.popLast() }
    }

    func clearEraserStrokes() {
        guard !editState.eraserStrokes.isEmpty else { return }
        mutateState { $0.eraserStrokes.removeAll() }
    }

    func addCloneStroke(_ stroke: CloneStampStroke) {
        guard !stroke.points.isEmpty else { return }
        mutateState { $0.cloneStrokes.append(stroke) }
    }

    func undoLastCloneStroke() {
        guard !editState.cloneStrokes.isEmpty else { return }
        mutateState { _ = $0.cloneStrokes.popLast() }
    }

    func clearCloneStrokes() {
        guard !editState.cloneStrokes.isEmpty else { return }
        mutateState { $0.cloneStrokes.removeAll() }
    }

    // MARK: - Overlays

    func beginAddText() {
        editingTextID = nil
        editingTextDraft = ""
        showAddTextSheet = true
    }

    func beginEditText(_ item: OverlayItem) {
        editingTextID = item.id
        editingTextDraft = item.text
        showAddTextSheet = true
    }

    func commitTextOverlay() {
        let trimmed = editingTextDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showAddTextSheet = false
            return
        }
        if let id = editingTextID, let idx = editState.overlayItems.firstIndex(where: { $0.id == id }) {
            mutateState { $0.overlayItems[idx].text = trimmed }
        } else {
            let item = OverlayItem(kind: .text, text: trimmed)
            mutateState { $0.overlayItems.append(item) }
            selectedOverlayID = item.id
        }
        showAddTextSheet = false
    }

    func addSymbolOverlay(_ symbolName: String) {
        let item = OverlayItem(kind: .symbol, symbolName: symbolName, scale: 1.0, colorHex: "#FFFFFF")
        mutateState { $0.overlayItems.append(item) }
        selectedOverlayID = item.id
    }

    func addShapeOverlay(_ shape: OverlayShapeType) {
        let item = OverlayItem(kind: .shape, shapeType: shape, scale: 1.0, colorHex: "#3B82F6", isFilled: false)
        mutateState { $0.overlayItems.append(item) }
        selectedOverlayID = item.id
    }

    func updateOverlayLive(_ item: OverlayItem) {
        guard let idx = editState.overlayItems.firstIndex(where: { $0.id == item.id }) else { return }
        editState.overlayItems[idx] = item
    }

    func deleteOverlay(_ id: UUID) {
        mutateState { $0.overlayItems.removeAll { $0.id == id } }
        if selectedOverlayID == id {
            selectedOverlayID = nil
        }
    }

    func clearDrawing() {
        drawing = PKDrawing()
        showToast("Dessin effacé")
    }

    // MARK: - Studio v3.0 Actions (Auto Ultra-HD, Horizon AI, Copy/Paste, Double Exposure)

    func runAutoUltraHD() {
        guard let asset else { return }
        setBusy(true, message: "Traitement Auto Ultra-HD optimal…")
        let current = editState
        let mask = foregroundMask
        let lut = activeLUT
        let doubleExp = doubleExposureImage
        let proc = processor

        Task {
            let optimized = await Task.detached(priority: .userInitiated) { () -> EditState in
                let preview = proc.buildPipelineImage(
                    asset: asset,
                    state: current,
                    foregroundMask: mask,
                    activeLUT: lut,
                    doubleExposureImage: doubleExp,
                    isPreview: true,
                    maxPreviewDimension: 720
                )
                return OptimalUHDEngine.computeOptimalState(for: preview, current: current, intensity: current.autoUHD.intensity)
            }.value

            pushUndo(editState)
            editState = optimized
            setBusy(false)
            scheduleRender(immediate: true)
            showToast("Mode Auto Ultra-HD optimal activé")
        }
    }

    func autoStraightenHorizon() {
        guard let asset else { return }
        setBusy(true, message: "Détection horizon (Vision IA)…")
        let baseCI = asset.baseCIImage
        let proc = processor

        Task {
            do {
                let angle = try await Task.detached(priority: .userInitiated) {
                    try AIEngine.detectHorizonAngleDegrees(for: baseCI, context: proc.context)
                }.value
                if abs(angle) < 0.08 {
                    showToast("Horizon déjà droit ✓")
                } else {
                    mutateState { $0.straightenDegrees = angle }
                    showToast(String(format: "Horizon redressé (%+.1f°)", angle))
                }
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func copyCurrentLook() {
        copiedLookState = PresetStore.sanitizedLook(from: editState)
        showToast("Réglages copiés dans le presse-papiers")
    }

    func pasteCopiedLook() {
        guard let look = copiedLookState else {
            showToast("Aucun réglage copié")
            return
        }
        mutateState { state in
            state.exposure = look.exposure
            state.contrast = look.contrast
            state.highlights = look.highlights
            state.shadows = look.shadows
            state.whites = look.whites
            state.blacks = look.blacks
            state.brightness = look.brightness
            state.gamma = look.gamma
            state.temperature = look.temperature
            state.tint = look.tint
            state.vibrance = look.vibrance
            state.saturation = look.saturation
            state.hue = look.hue
            state.blackAndWhite = look.blackAndWhite
            state.toneCurves = look.toneCurves
            state.hslMixer = look.hslMixer
            state.colorGrading = look.colorGrading
            state.sharpness = look.sharpness
            state.clarity = look.clarity
            state.noiseReduction = look.noiseReduction
            state.vignette = look.vignette
            state.grain = look.grain
            state.fade = look.fade
            state.bloom = look.bloom
            state.creativeStudio.halation = look.creativeStudio.halation
            state.selectedPresetID = look.selectedPresetID
            state.presetIntensity = look.presetIntensity
        }
        showToast("Réglages collés")
    }

    func loadDoubleExposure(from item: PhotosPickerItem?) {
        guard let item else { return }
        setBusy(true, message: "Chargement 2e photo…")
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let ui = UIImage(data: data),
                      let ci = CIImage(image: ui) else {
                    throw RawLoaderError.unreadableImage
                }
                self.doubleExposureImage = ci
                self.doubleExposureName = "Calque photo"
                self.scheduleRender(immediate: true)
                self.showToast("Double exposition ajoutée")
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func clearDoubleExposure() {
        doubleExposureImage = nil
        doubleExposureName = nil
        scheduleRender(immediate: true)
        showToast("2e photo retirée")
    }

    func autoSaveIfNeeded() {
        guard autoSaveEnabled, asset != nil, editState.isModified else { return }
        saveCurrentProject()
    }

    // MARK: - Studio v4.0 Actions (Smart Auto Parfait, Portrait Faces, Smart Crop, Snapshots)

    func runSmartAutoPerfect() {
        guard let asset else { return }
        setBusy(true, message: "Analyse intelligente de la photo…")
        let baseState = EditState()
        let baseCI = asset.baseCIImage
        let proc = processor

        Task {
            let (optimized, report, faces) = await Task.detached(priority: .userInitiated) { () -> (EditState, SmartAutoReport, [CGRect]) in
                let foundFaces = (try? PortraitAIEngine.detectFaces(in: baseCI, context: proc.context)) ?? []
                let (state, rep) = SmartAutoEngine.analyzeAndOptimize(image: baseCI, current: baseState, context: proc.context)
                return (state, rep, foundFaces)
            }.value

            pushUndo(editState)
            // Preserve user's crop/geometry/layers/frame while optimizing tone/color/balance
            var merged = editState
            merged.exposure = optimized.exposure
            merged.contrast = optimized.contrast
            merged.highlights = optimized.highlights
            merged.shadows = optimized.shadows
            merged.whites = optimized.whites
            merged.blacks = optimized.blacks
            merged.dehaze = optimized.dehaze
            merged.temperature = optimized.temperature
            merged.tint = optimized.tint
            merged.vibrance = optimized.vibrance
            merged.clarity = optimized.clarity
            merged.sharpness = optimized.sharpness
            if !faces.isEmpty {
                merged.portrait.faceBrighten = max(merged.portrait.faceBrighten, optimized.portrait.faceBrighten)
                merged.portrait.skinSmoothing = max(merged.portrait.skinSmoothing, optimized.portrait.skinSmoothing)
            }
            self.detectedFaces = faces
            self.detectedFaceCount = faces.count
            self.didScanFaces = true
            self.editState = merged
            self.smartAutoReport = report
            setBusy(false)
            scheduleRender(immediate: true)
            showToast("Auto Parfait · \(report.summaryLine)")
        }
    }

    func detectFacesIfNeeded(force: Bool = false) {
        guard let asset else { return }
        if didScanFaces && !force { return }
        setBusy(true, message: "Détection des visages (Vision)…")
        let baseCI = asset.baseCIImage
        let proc = processor

        Task {
            do {
                let faces = try await Task.detached(priority: .userInitiated) {
                    try PortraitAIEngine.detectFaces(in: baseCI, context: proc.context)
                }.value
                self.detectedFaces = faces
                self.detectedFaceCount = faces.count
                self.didScanFaces = true
                self.scheduleRender(immediate: true)
                self.showToast(faces.isEmpty ? "Aucun visage détecté" : "\(faces.count) visage(s) détecté(s)")
            } catch {
                showError(error.localizedDescription)
            }
            setBusy(false)
        }
    }

    func applySmartAutoCrop(targetRatio: CGFloat) {
        guard let asset else { return }
        let baseCI = asset.baseCIImage
        let proc = processor
        setBusy(true, message: "Cadrage intelligent…")

        Task {
            let faces: [CGRect]
            if didScanFaces {
                faces = detectedFaces
            } else {
                faces = (try? await Task.detached(priority: .userInitiated) {
                    try PortraitAIEngine.detectFaces(in: baseCI, context: proc.context)
                }.value) ?? []
                self.detectedFaces = faces
                self.detectedFaceCount = faces.count
                self.didScanFaces = true
            }
            let smartRect = PortraitAIEngine.computeSmartCropRect(
                imageSize: asset.document.pixelSize,
                faces: faces,
                targetAspect: targetRatio
            )
            mutateState { $0.cropRect = smartRect }
            setBusy(false)
            scheduleRender(immediate: true)
            showToast(faces.isEmpty ? "Recadrage centré appliqué" : "Recadré sur \(faces.count) visage(s)")
        }
    }

    func saveSnapshot(named rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Variante \(snapshots.count + 1)" : trimmed
        let snap = SnapshotEntry(name: name, state: editState)
        snapshots.insert(snap, at: 0)
        showToast("Snapshot « \(name) » enregistré")
    }

    func applySnapshot(_ entry: SnapshotEntry) {
        pushUndo(editState)
        editState = entry.state
        scheduleRender(immediate: true)
        showToast("Variante « \(entry.name) » chargée")
    }

    func deleteSnapshot(_ id: UUID) {
        snapshots.removeAll { $0.id == id }
    }

    func cycleCompareMode() {
        switch compareMode {
        case .off: compareMode = .split
        case .split: compareMode = .sideBySide
        case .sideBySide: compareMode = .off
        }
    }

    // MARK: - Export

    func renderExport(settings: ExportSettings) async throws -> ExportedFile {
        guard let asset else {
            throw RawLoaderError.unreadableImage
        }
        let state = editState
        let mask = foregroundMask
        let faces = detectedFaces
        let lut = activeLUT
        let doubleExp = doubleExposureImage
        let currentDrawing = drawing
        let canvasSize = drawingCanvasSize
        let proc = processor

        let file = try await Task.detached(priority: .userInitiated) {
            try ExportEngine.export(
                asset: asset,
                state: state,
                foregroundMask: mask,
                detectedFaces: faces,
                activeLUT: lut,
                doubleExposureImage: doubleExp,
                drawing: currentDrawing,
                drawingCanvasSize: canvasSize,
                settings: settings,
                processor: proc
            )
        }.value
        autoSaveIfNeeded()
        return file
    }

    func saveFileToPhotos(_ exported: ExportedFile) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ExportError.encodingFailed("Autorisation Photothèque refusée.")
        }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = exported.fileName
            request.addResource(with: .photo, data: exported.data, options: options)
        }
    }

    // MARK: - Helpers

    func setBusy(_ busy: Bool, message: String? = nil) {
        isProcessing = busy
        processingMessage = busy ? message : nil
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            if !Task.isCancelled {
                self.toastMessage = nil
            }
        }
    }

    func showError(_ message: String) {
        errorMessage = message
        isShowingError = true
    }
}
