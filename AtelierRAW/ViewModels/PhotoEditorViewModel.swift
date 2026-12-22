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
    @Published var histogram: HistogramData = .empty
    @Published var presetThumbnails: [String: UIImage] = [:]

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
    @Published var activeAITab: AIToolTab = .enhance
    @Published var activeLayerTab: LayerSubTool = .draw

    @Published var showHistogram = true
    @Published var isComparing = false
    @Published var compareSplit: CGFloat = 0.5
    @Published var isSplitCompareMode = false

    @Published var isDrawingActive = false
    @Published var isEraserBrushActive = false
    @Published var eraserBrushSize: CGFloat = 0.045
    @Published var selectedOverlayID: UUID?

    // MARK: - Sheets & Alerts
    @Published var showDocumentPicker = false
    @Published var showExportSheet = false
    @Published var showMetadataSheet = false
    @Published var showAddTextSheet = false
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
    private var renderTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var stateBeforeGesture: EditState?

    var hasImage: Bool { asset != nil }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var isRAWDocument: Bool { asset?.document.isRAW ?? false }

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

    // MARK: - Loading Images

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
                applyLoadedAsset(loaded)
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
                applyLoadedAsset(loaded)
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
            applyLoadedAsset(loaded)
            setBusy(false)
            showToast("Photo démo chargée · teste tous les outils")
        }
    }

    private func applyLoadedAsset(_ loaded: LoadedImageAsset) {
        self.asset = loaded
        self.editState = EditState()
        self.drawing = PKDrawing()
        self.foregroundMask = nil
        self.undoStack.removeAll()
        self.redoStack.removeAll()
        self.selectedOverlayID = nil
        self.isDrawingActive = false
        self.isEraserBrushActive = false
        self.activeAdjustCategory = loaded.document.isRAW ? .raw : .light

        // Render clean baseline original preview
        let baseline = processor.buildPipelineImage(
            asset: loaded,
            state: EditState(),
            foregroundMask: nil,
            isPreview: true,
            maxPreviewDimension: 1400
        )
        self.originalPreviewImage = processor.renderUIImage(from: baseline)
        self.renderedPreviewImage = self.originalPreviewImage

        // Generate preset thumbnails in background
        generatePresetThumbnails(for: loaded)
        scheduleRender(immediate: true)
    }

    private func generatePresetThumbnails(for loaded: LoadedImageAsset) {
        let base = loaded.baseCIImage
        let processor = self.processor
        Task.detached(priority: .utility) {
            var map: [String: UIImage] = [:]
            for preset in FilterPreset.all {
                if let thumb = processor.renderPresetThumbnail(source: base, preset: preset, maxSide: 140) {
                    map[preset.id] = thumb
                }
            }
            await MainActor.run {
                self.presetThumbnails = map
            }
        }
    }

    // MARK: - History & Mutations

    func beginInteractiveChange() {
        if stateBeforeGesture == nil {
            stateBeforeGesture = editState
        }
    }

    func endInteractiveChange() {
        guard let before = stateBeforeGesture else { return }
        stateBeforeGesture = nil
        if before != editState {
            pushUndo(before)
        }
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
        selectedOverlayID = nil
        scheduleRender(immediate: true)
        showToast("Réglages réinitialisés")
    }

    func resetAdjustments() {
        pushUndo(editState)
        editState.resetAdjustmentsOnly()
        scheduleRender(immediate: true)
        showToast("Couleurs & lumière réinitialisées")
    }

    // MARK: - Live Preview Rendering

    func scheduleRender(immediate: Bool = false) {
        guard let asset else { return }
        let stateSnapshot = editState
        let maskSnapshot = foregroundMask
        let shouldApplyCrop = (activeTool != .crop)
        let proc = processor

        renderTask?.cancel()
        renderTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 16_000_000) // ~60Hz debounce
                if Task.isCancelled { return }
            }

            let output = await Task.detached(priority: .userInitiated) { () -> (UIImage?, HistogramData) in
                let ci = proc.buildPipelineImage(
                    asset: asset,
                    state: stateSnapshot,
                    foregroundMask: maskSnapshot,
                    isPreview: true,
                    maxPreviewDimension: 1400,
                    applyCrop: shouldApplyCrop
                )
                let ui = proc.renderUIImage(from: ci)
                let hist = HistogramEngine.compute(from: ci, context: proc.context)
                return (ui, hist)
            }.value

            if Task.isCancelled { return }
            if let img = output.0 {
                self.renderedPreviewImage = img
            }
            self.histogram = output.1
        }
    }

    // MARK: - AI Tools

    func runAutoEnhance() {
        guard let asset else { return }
        setBusy(true, message: "Analyse IA de la lumière…")
        let current = editState
        let mask = foregroundMask
        let proc = processor

        Task {
            let enhanced = await Task.detached(priority: .userInitiated) { () -> EditState in
                let preview = proc.buildPipelineImage(asset: asset, state: current, foregroundMask: mask, isPreview: true, maxPreviewDimension: 640)
                return AIEngine.computeAutoEnhance(for: preview, current: current)
            }.value

            pushUndo(editState)
            editState = enhanced
            setBusy(false)
            scheduleRender(immediate: true)
            showToast("Amélioration IA appliquée")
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

    func updateOverlay(_ item: OverlayItem, recordHistory: Bool = false) {
        guard let idx = editState.overlayItems.firstIndex(where: { $0.id == item.id }) else { return }
        if recordHistory {
            mutateState { $0.overlayItems[idx] = item }
        } else {
            editState.overlayItems[idx] = item
        }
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

    // MARK: - Export

    func renderExport(settings: ExportSettings) async throws -> ExportedFile {
        guard let asset else {
            throw RawLoaderError.unreadableImage
        }
        let state = editState
        let mask = foregroundMask
        let currentDrawing = drawing
        let canvasSize = drawingCanvasSize
        let proc = processor

        return try await Task.detached(priority: .userInitiated) {
            try ExportEngine.export(
                asset: asset,
                state: state,
                foregroundMask: mask,
                drawing: currentDrawing,
                drawingCanvasSize: canvasSize,
                settings: settings,
                processor: proc
            )
        }.value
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
