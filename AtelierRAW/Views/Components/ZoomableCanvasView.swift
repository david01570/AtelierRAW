import SwiftUI
import PencilKit

/// Main studio canvas supporting zoom/pan, checkerboard transparency, Before/After split slider,
/// PencilKit drawing, Magic Eraser brush, interactive crop frame, and drag/pinch/rotate overlays.
struct ZoomableCanvasView: View {
    @ObservedObject var viewModel: PhotoEditorViewModel
    let selectedAspect: CropAspectPreset

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

    private var disableZoomGestures: Bool {
        viewModel.isDrawingActive ||
        viewModel.isEraserBrushActive ||
        viewModel.activeTool == .crop ||
        viewModel.selectedOverlayID != nil
    }

    var body: some View {
        GeometryReader { outer in
            if let displayImage = viewModel.renderedPreviewImage {
                let fitSize = aspectFitSize(for: displayImage.size, in: outer.size.insetBy(dx: 12, dy: 12))

                ZStack {
                    Color.clear

                    ZStack {
                        // Transparency checkerboard for AI cutout PNG/TIFF/WebP previews
                        if viewModel.editState.backgroundMode == .transparent {
                            CheckerboardBackground()
                                .frame(width: fitSize.width, height: fitSize.height)
                        }

                        // Primary image (Before/After split or full)
                        if viewModel.isSplitCompareMode, let orig = viewModel.originalPreviewImage {
                            splitComparisonView(original: orig, edited: displayImage, size: fitSize)
                        } else {
                            let imgToShow = (viewModel.isComparing ? (viewModel.originalPreviewImage ?? displayImage) : displayImage)
                            Image(uiImage: imgToShow)
                                .resizable()
                                .scaledToFit()
                                .frame(width: fitSize.width, height: fitSize.height)
                        }

                        // PencilKit freehand drawing layer (always visible, interactive when Draw tool active)
                        DrawingCanvasView(
                            drawing: $viewModel.drawing,
                            isActive: viewModel.isDrawingActive && viewModel.activeTool == .layers,
                            onCanvasSizeChanged: { size in
                                viewModel.drawingCanvasSize = size
                            }
                        )
                        .frame(width: fitSize.width, height: fitSize.height)
                        .allowsHitTesting(viewModel.isDrawingActive && viewModel.activeTool == .layers)

                        // Text, Sticker & Shape overlays
                        OverlayItemsView(
                            items: viewModel.editState.overlayItems,
                            canvasSize: fitSize,
                            selectedID: viewModel.selectedOverlayID,
                            isInteractive: viewModel.activeTool == .layers && !viewModel.isDrawingActive,
                            onSelect: { id in viewModel.selectedOverlayID = id },
                            onUpdate: { updated, commit in
                                viewModel.updateOverlay(updated, recordHistory: commit)
                            },
                            onEditText: { item in viewModel.beginEditText(item) },
                            onDelete: { id in viewModel.deleteOverlay(id) }
                        )

                        // Magic Eraser interactive brush overlay
                        if viewModel.isEraserBrushActive && viewModel.activeTool == .ai {
                            MagicEraserOverlayView(
                                imageSize: fitSize,
                                brushRelativeRadius: viewModel.eraserBrushSize,
                                onCommitStroke: { stroke in
                                    viewModel.addEraserStroke(stroke)
                                }
                            )
                        }

                        // Interactive Crop frame overlay
                        if viewModel.activeTool == .crop {
                            CropOverlayView(
                                cropRect: $viewModel.editState.cropRect,
                                containerSize: fitSize,
                                aspectRatio: selectedAspect.ratio,
                                onEditingBegan: {
                                    viewModel.beginInteractiveChange()
                                },
                                onEditingEnded: {
                                    viewModel.endInteractiveChange()
                                }
                            )
                        }
                    }
                    .frame(width: fitSize.width, height: fitSize.height)
                    .scaleEffect(zoomScale)
                    .offset(panOffset)
                    .clipped()
                    .shadow(color: .black.opacity(0.55), radius: 18, y: 6)

                    // Histogram overlay top-left
                    if viewModel.showHistogram {
                        VStack {
                            HStack {
                                HistogramView(data: viewModel.histogram)
                                Spacer()
                            }
                            Spacer()
                        }
                        .padding(12)
                    }

                    // Active badge (Before / RAW / Upscale 2x/4x) top-right
                    VStack {
                        HStack {
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) {
                                if viewModel.isComparing {
                                    statusPill(text: "AVANT (ORIGINAL)", color: Theme.rawAmber)
                                }
                                if let doc = viewModel.asset?.document, doc.isRAW {
                                    statusPill(text: "RAW \(doc.bitDepth)-BIT", color: Theme.rawAmber)
                                } else if let doc = viewModel.asset?.document, doc.isTIFF {
                                    statusPill(text: "TIFF \(doc.bitDepth)-BIT", color: Theme.accent)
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

            // Divider handle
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
