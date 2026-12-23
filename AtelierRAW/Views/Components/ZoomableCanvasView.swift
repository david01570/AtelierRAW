import SwiftUI
import PencilKit

/// Main studio canvas supporting zoom/pan, checkerboard transparency, Zebra clipping warnings,
/// Before/After split slider, PencilKit drawing, Magic Eraser & Clone Stamp with Precision Loupe,
/// interactive crop frame, and blend-mode overlays.
struct ZoomableCanvasView: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    let selectedAspect: CropAspectPreset

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

    private var disableZoomGestures: Bool {
        viewModel.isDrawingActive ||
        viewModel.isRetouchBrushActive ||
        viewModel.activeTool == .crop ||
        (viewModel.activeTool == .ai && viewModel.activeAITab == .gradients) ||
        viewModel.selectedOverlayID != nil
    }

    var body: some View {
        GeometryReader { outer in
            if let displayImage = viewModel.renderedPreviewImage {
                let withPalette: UIImage = {
                    if viewModel.editState.showPaletteBanner && !viewModel.extractedPalette.isEmpty && !viewModel.isComparing && viewModel.activeTool != .crop {
                        return ColorPaletteEngine.applyPaletteBanner(to: displayImage, swatches: viewModel.extractedPalette)
                    }
                    return displayImage
                }()
                let frameSettings = viewModel.editState.frameSettings
                let showLiveFrame = frameSettings.isActive && !viewModel.isComparing && viewModel.activeTool != .crop
                let baseImage: UIImage = {
                    guard showLiveFrame, let doc = viewModel.asset?.document else { return withPalette }
                    return RetouchEngine.applyFrame(to: withPalette, settings: frameSettings, document: doc)
                }()
                let fitSize = aspectFitSize(for: baseImage.size, in: outer.size.insetBy(dx: 12, dy: 12))

                ZStack {
                    Color.clear

                    ZStack {
                        // Transparency checkerboard for AI cutout PNG/TIFF/WebP previews
                        if viewModel.editState.backgroundMode == .transparent && !showLiveFrame {
                            CheckerboardBackground()
                                .frame(width: fitSize.width, height: fitSize.height)
                        }

                        // Primary image (Off / Split / Side-by-Side comparison)
                        if viewModel.compareMode == .split, let orig = viewModel.originalPreviewImage {
                            splitComparisonView(original: orig, edited: baseImage, size: fitSize)
                        } else if viewModel.compareMode == .sideBySide, let orig = viewModel.originalPreviewImage {
                            sideBySideComparisonView(original: orig, edited: baseImage, size: fitSize)
                        } else {
                            let imgToShow = (viewModel.isComparing ? (viewModel.originalPreviewImage ?? displayImage) : baseImage)
                            Image(uiImage: imgToShow)
                                .resizable()
                                .scaledToFit()
                                .frame(width: fitSize.width, height: fitSize.height)
                        }

                        // Highlight / Shadow clipping Zebra overlay (Lightroom-style)
                        if viewModel.showClippingOverlay, !viewModel.isComparing, let zebra = viewModel.clippingOverlayImage {
                            Image(uiImage: zebra)
                                .resizable()
                                .scaledToFit()
                                .frame(width: fitSize.width, height: fitSize.height)
                                .allowsHitTesting(false)
                        }

                        // PencilKit freehand drawing layer
                        DrawingCanvasView(
                            drawing: $viewModel.drawing,
                            isActive: viewModel.isDrawingActive && viewModel.activeTool == .layers,
                            onCanvasSizeChanged: { size in
                                viewModel.drawingCanvasSize = size
                            }
                        )
                        .frame(width: fitSize.width, height: fitSize.height)
                        .allowsHitTesting(viewModel.isDrawingActive && viewModel.activeTool == .layers)

                        // Text, Sticker & Shape overlays (with fixed undo + blend modes)
                        OverlayItemsView(
                            items: viewModel.editState.overlayItems,
                            canvasSize: fitSize,
                            selectedID: viewModel.selectedOverlayID,
                            isInteractive: viewModel.activeTool == .layers && !viewModel.isDrawingActive,
                            onSelect: { id in viewModel.selectedOverlayID = id },
                            onEditingBegan: { viewModel.beginInteractiveChange() },
                            onUpdateLive: { updated in viewModel.updateOverlayLive(updated) },
                            onEditingEnded: { viewModel.endInteractiveChange() },
                            onEditText: { item in viewModel.beginEditText(item) },
                            onDelete: { id in viewModel.deleteOverlay(id) }
                        )

                        // Magic Eraser & Clone Stamp overlay with live 2.6x Precision Loupe
                        if viewModel.isRetouchBrushActive && viewModel.activeTool == .ai {
                            MagicEraserOverlayView(
                                imageSize: fitSize,
                                previewImage: displayImage,
                                brushRelativeRadius: viewModel.retouchBrushSize,
                                mode: viewModel.activeRetouchMode,
                                cloneSourcePoint: viewModel.cloneSourcePoint,
                                isPickingSource: viewModel.isPickingCloneSource,
                                onPickSource: { pt in
                                    viewModel.cloneSourcePoint = pt
                                    viewModel.isPickingCloneSource = false
                                    viewModel.showToast("Source mémorisée · peins pour dupliquer")
                                },
                                onCommitEraserStroke: { stroke in
                                    viewModel.addEraserStroke(stroke)
                                },
                                onCommitCloneStroke: { stroke in
                                    viewModel.addCloneStroke(stroke)
                                }
                            )
                        }

                        // Interactive Linear & Radial Gradient Mask handles
                        if viewModel.activeTool == .ai && viewModel.activeAITab == .gradients {
                            GradientMaskOverlayView(
                                imageSize: fitSize,
                                kind: viewModel.activeGradientKind,
                                linearMask: $viewModel.editState.linearGradientMask,
                                radialMask: $viewModel.editState.radialGradientMask,
                                onEditingBegan: { viewModel.beginInteractiveChange() },
                                onEditingEnded: {
                                    viewModel.endInteractiveChange()
                                    viewModel.scheduleRender(immediate: true)
                                }
                            )
                        }

                        // Interactive Crop frame overlay
                        if viewModel.activeTool == .crop {
                            CropOverlayView(
                                cropRect: $viewModel.editState.cropRect,
                                containerSize: fitSize,
                                aspectRatio: selectedAspect.ratio,
                                onEditingBegan: { viewModel.beginInteractiveChange() },
                                onEditingEnded: { viewModel.endInteractiveChange() }
                            )
                        }
                    }
                    .frame(width: fitSize.width, height: fitSize.height)
                    .scaleEffect(zoomScale)
                    .offset(panOffset)
                    .clipped()
                    .shadow(color: .black.opacity(0.55), radius: 18, y: 6)

                    // Histogram overlay top-left (hidden in fullscreen focus)
                    if viewModel.showHistogram && !viewModel.isFullscreenFocus {
                        VStack {
                            HStack {
                                HistogramView(data: viewModel.histogram)
                                Spacer()
                            }
                            Spacer()
                        }
                        .padding(12)
                    }

                    // Active status badges top-right (hidden in fullscreen focus)
                    if !viewModel.isFullscreenFocus {
                        VStack {
                            HStack {
                                Spacer()
                                VStack(alignment: .trailing, spacing: 5) {
                                    if viewModel.isComparing {
                                        statusPill(text: "AVANT (ORIGINAL)", color: Theme.rawAmber)
                                    }
                                    if viewModel.editState.autoUHD.isEnabled {
                                        statusPill(text: "AUTO ULTRA-HD", color: Theme.aiPurple)
                                    }
                                    if viewModel.showClippingOverlay {
                                        statusPill(text: "ZEBRA R/B", color: Theme.danger)
                                    }
                                    if let doc = viewModel.asset?.document, doc.isRAW {
                                        statusPill(text: "RAW \(doc.bitDepth)-BIT", color: Theme.rawAmber)
                                    } else if let doc = viewModel.asset?.document, doc.isTIFF {
                                        statusPill(text: "TIFF \(doc.bitDepth)-BIT", color: Theme.accent)
                                    }
                                    if viewModel.activeLUT != nil {
                                        statusPill(text: "LUT .CUBE", color: Theme.rawAmber)
                                    }
                                    if viewModel.doubleExposureImage != nil {
                                        statusPill(text: "2× EXPO", color: Theme.accent)
                                    }
                                    if viewModel.editState.frameSettings.isActive {
                                        statusPill(text: "CADRE", color: Theme.success)
                                    }
                                    if viewModel.editState.upscaleFactor != .none {
                                        statusPill(text: "UPSCALE \(viewModel.editState.upscaleFactor.label)", color: Theme.aiPurple)
                                    }
                                }
                            }
                            Spacer()
                        }
                        .padding(12)
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    TapGesture(count: 2)
                        .onEnded {
                            guard !disableZoomGestures else { return }
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                if zoomScale > 1.05 {
                                    zoomScale = 1.0
                                    lastZoomScale = 1.0
                                    panOffset = .zero
                                    lastPanOffset = .zero
                                } else {
                                    zoomScale = 2.4
                                    lastZoomScale = 2.4
                                }
                            }
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            guard !disableZoomGestures else { return }
                            zoomScale = max(1.0, min(6.0, lastZoomScale * value))
                        }
                        .onEnded { _ in
                            lastZoomScale = zoomScale
                            if zoomScale <= 1.02 {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    zoomScale = 1.0
                                    lastZoomScale = 1.0
                                    panOffset = .zero
                                    lastPanOffset = .zero
                                }
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            guard !disableZoomGestures, zoomScale > 1.02 else { return }
                            panOffset = CGSize(
                                width: lastPanOffset.width + value.translation.width,
                                height: lastPanOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            lastPanOffset = panOffset
                        }
                )
            } else {
                ProgressView()
                    .tint(Theme.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func splitComparisonView(original: UIImage, edited: UIImage, size: CGSize) -> some View {
        let splitX = size.width * viewModel.compareSplit
        ZStack {
            Image(uiImage: edited)
                .resizable()
                .scaledToFit()
                .frame(width: size.width, height: size.height)

            Image(uiImage: original)
                .resizable()
                .scaledToFit()
                .frame(width: size.width, height: size.height)
                .mask(
                    HStack(spacing: 0) {
                        Rectangle().frame(width: splitX)
                        Spacer(minLength: 0)
                    }
                )

            ZStack {
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: size.height)
                Circle()
                    .fill(Color.white)
                    .frame(width: 28, height: 28)
                    .shadow(radius: 4)
                    .overlay(
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                    )
            }
            .position(x: splitX, y: size.height / 2)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        guard size.width > 1 else { return }
                        viewModel.compareSplit = max(0.05, min(0.95, value.location.x / size.width))
                    }
            )
        }
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func sideBySideComparisonView(original: UIImage, edited: UIImage, size: CGSize) -> some View {
        HStack(spacing: 4) {
            ZStack(alignment: .bottomLeading) {
                Image(uiImage: original)
                    .resizable()
                    .scaledToFit()
                statusPill(text: "AVANT", color: Theme.rawAmber)
                    .padding(6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ZStack(alignment: .bottomTrailing) {
                Image(uiImage: edited)
                    .resizable()
                    .scaledToFit()
                statusPill(text: "APRÈS", color: Theme.accent)
                    .padding(6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
    }

    private func statusPill(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(color.opacity(0.88)))
    }

    private func aspectFitSize(for imageSize: CGSize, in containerSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return CGSize(width: 100, height: 100)
        }
        let imgRatio = imageSize.width / imageSize.height
        let boxRatio = containerSize.width / containerSize.height
        if imgRatio > boxRatio {
            let w = containerSize.width
            return CGSize(width: w, height: w / imgRatio)
        } else {
            let h = containerSize.height
            return CGSize(width: h * imgRatio, height: h)
        }
    }
}

private extension CGSize {
    func insetBy(dx: CGFloat, dy: CGFloat) -> CGSize {
        CGSize(width: max(40, width - dx * 2), height: max(40, height - dy * 2))
    }
}

/// Subtle dark checkerboard rendered behind transparent background-removed photos.
struct CheckerboardBackground: View {
    let cellSize: CGFloat = 10

    var body: some View {
        Canvas { ctx, size in
            let cols = Int(ceil(size.width / cellSize))
            let rows = Int(ceil(size.height / cellSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let isLight = (r + c) % 2 == 0
                    let rect = CGRect(x: CGFloat(c) * cellSize, y: CGFloat(r) * cellSize, width: cellSize, height: cellSize)
                    ctx.fill(
                        Path(rect),
                        with: .color(isLight ? Color(white: 0.24) : Color(white: 0.16))
                    )
                }
            }
        }
    }
}
