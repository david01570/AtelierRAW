import CoreImage
import CoreGraphics
import UIKit
import PencilKit

/// Metal-backed, 16-bit floating-point non-destructive CoreImage rendering pipeline.
final class ImageProcessor {
    let context: CIContext
    let workingColorSpace: CGColorSpace

    init() {
        let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            ?? CGColorSpace(name: CGColorSpace.displayP3)
            ?? CGColorSpaceCreateDeviceRGB()
        self.workingColorSpace = space

        self.context = CIContext(options: [
            .workingColorSpace: space,
            .workingFormat: CIFormat.RGBAh,
            .useSoftwareRenderer: false,
            .cacheIntermediates: true
        ])
    }

    /// Renders the full non-destructive edit stack to a CIImage.
    /// - Parameters:
    ///   - asset: Loaded source image / optional RAW filter.
    ///   - state: Current EditState.
    ///   - foregroundMask: Optional Vision foreground cutout mask aligned to base image extent.
    ///   - isPreview: When true, caps dimensions to keep interactive editing fluid at 60fps.
    ///   - maxPreviewDimension: Maximum long edge during interactive editing.
    func buildPipelineImage(
        asset: LoadedImageAsset,
        state: EditState,
        foregroundMask: CIImage?,
        detectedFaces: [CGRect] = [],
        activeLUT: ParsedCubeLUT? = nil,
        doubleExposureImage: CIImage? = nil,
        proofGradientMask: GradientMaskKind? = nil,
        isPreview: Bool,
        isInteractive: Bool = false,
        maxPreviewDimension: CGFloat = 1600,
        applyCrop: Bool = true
    ) -> CIImage {
        var image = baseSourceImage(asset: asset, state: state, isPreview: isPreview)
        image = normalizeOrigin(image)

        // Downscale early for responsive interactive previews
        if isPreview {
            let maxSide = max(image.extent.width, image.extent.height)
            if maxSide > maxPreviewDimension {
                let scale = maxPreviewDimension / maxSide
                image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                image = normalizeOrigin(image)
            }
        }

        // 1. Magic Eraser & Clone Stamp
        if !state.eraserStrokes.isEmpty {
            image = AIEngine.applyMagicEraser(to: image, strokes: state.eraserStrokes)
            image = normalizeOrigin(image)
        }
        if !state.cloneStrokes.isEmpty {
            image = RetouchEngine.applyCloneStamp(to: image, strokes: state.cloneStrokes, context: context)
            image = normalizeOrigin(image)
        }

        // 2. Portrait AI (Skin smoothing, face brightening, red-eye, privacy blur)
        if !state.portrait.isNeutral {
            image = PortraitAIEngine.applyPortraitRetouch(to: image, faces: detectedFaces, state: state.portrait)
            image = normalizeOrigin(image)
        }

        // 3. Local AI Mask Adjustments (Subject vs Background via Vision mask)
        if state.hasLocalMaskChanges, let mask = foregroundMask {
            image = applyLocalMaskAdjustments(to: image, mask: mask, state: state)
            image = normalizeOrigin(image)
        }

        // 4. AI Background replacement / cutout (+ optional studio rim outline & drop shadow)
        if state.backgroundMode != .original, let mask = foregroundMask {
            image = applyBackgroundReplacement(to: image, mask: mask, state: state)
            image = normalizeOrigin(image)
        }

        // 5. Double Exposure secondary image layer
        if let overlayImg = doubleExposureImage {
            image = StudioEffectsEngine.applyDoubleExposure(
                base: image,
                overlay: overlayImg,
                opacity: state.creativeStudio.doubleExposureOpacity,
                blendMode: state.creativeStudio.doubleExposureBlendMode
            )
            image = normalizeOrigin(image)
        }

        // 6. Presets + Light + Color + Detail + Effects
        image = applyColorAndTone(to: image, state: state)

        // 7. Dehaze (atmospheric contrast recovery)
        if abs(state.dehaze) > 0.005 {
            image = StudioEffectsEngine.applyDehaze(to: image, amount: state.dehaze)
            image = normalizeOrigin(image)
        }

        // 8. Cult Analog Film Stock Emulator (Portra 400, CineStill 800T, Velvia 50, HP5, Tri-X, Ektachrome)
        var effectiveCurves = state.toneCurves
        var effectiveGrading = state.colorGrading
        var extraHalation = state.creativeStudio.halation
        if let recipe = FilmStockRecipe.recipe(for: state.filmStock), state.filmStockIntensity > 0.01 {
            let f = max(0.0, min(1.0, state.filmStockIntensity))
            if abs(recipe.exposure * f) > 0.002 {
                image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: recipe.exposure * f])
            }
            if abs(recipe.temperature * f) > 0.2 || abs(recipe.tint * f) > 0.2 {
                image = image.applyingFilter("CITemperatureAndTint", parameters: [
                    "inputNeutral": CIVector(x: 6500, y: 0),
                    "inputTargetNeutral": CIVector(x: 6500 - recipe.temperature * f * 30.0, y: recipe.tint * f * 1.1)
                ])
            }
            let sat: Double = (recipe.forceBW && f > 0.45) ? 0.0 : max(0.0, 1.0 + recipe.saturation * f)
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: max(0.25, 1.0 + recipe.contrast * f * 0.6),
                kCIInputSaturationKey: sat
            ])
            if abs(recipe.vibrance * f) > 0.002 && !recipe.forceBW {
                image = image.applyingFilter("CIVibrance", parameters: ["inputAmount": recipe.vibrance * f])
            }
            if recipe.fade * f > 0.005 {
                let y0 = min(0.24, recipe.fade * f * 0.22)
                image = image.applyingFilter("CIToneCurve", parameters: [
                    "inputPoint0": CIVector(x: 0.0, y: y0),
                    "inputPoint1": CIVector(x: 0.25, y: 0.25 + y0 * 0.35),
                    "inputPoint2": CIVector(x: 0.50, y: 0.50),
                    "inputPoint3": CIVector(x: 0.75, y: 0.75),
                    "inputPoint4": CIVector(x: 1.0, y: 1.0 - y0 * 0.16)
                ])
            }
            if recipe.vignette * f > 0.01 {
                image = image.applyingFilter("CIVignette", parameters: [
                    kCIInputIntensityKey: recipe.vignette * f * 1.25,
                    kCIInputRadiusKey: 1.6
                ])
            }
            if recipe.grain * f > 0.01, let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: image.extent) {
                let mono = noise.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputGVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputBVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: recipe.grain * f * 0.20),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
                ])
                image = mono.applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: image]).cropped(to: image.extent)
            }
            extraHalation = max(extraHalation, recipe.halation * f)
            if effectiveGrading.shadows.isNeutral && !recipe.shadowTint.isNeutral {
                effectiveGrading.shadows = ColorWheelValue(hue: recipe.shadowTint.hue, saturation: recipe.shadowTint.saturation * f)
            }
            if effectiveGrading.highlights.isNeutral && !recipe.highlightTint.isNeutral {
                effectiveGrading.highlights = ColorWheelValue(hue: recipe.highlightTint.hue, saturation: recipe.highlightTint.saturation * f)
            }
            _ = effectiveCurves
        }

        // 9. Linear & Radial Gradient Masks (Lightroom-style)
        if state.linearGradientMask.isActive,
           let mask = StudioEffectsEngine.makeLinearMask(for: state.linearGradientMask, extent: image.extent) {
            let adjusted = applyLocalAdjustment(state.linearGradientMask.adjustment, to: image)
            image = adjusted.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ]).cropped(to: image.extent)
        }
        if state.radialGradientMask.isActive,
           let mask = StudioEffectsEngine.makeRadialMask(for: state.radialGradientMask, extent: image.extent) {
            let adjusted = applyLocalAdjustment(state.radialGradientMask.adjustment, to: image)
            image = adjusted.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask
            ]).cropped(to: image.extent)
        }

        // 10. CineStill-style highlight Halation
        if extraHalation > 0.005 {
            image = StudioEffectsEngine.applyHalation(to: image, intensity: extraHalation)
            image = normalizeOrigin(image)
        }

        // 11. Adaptive 3D Color Cube (17^3 during slider drag for 60fps, 32^3 when idle/export)
        if !effectiveCurves.isNeutral || !state.hslMixer.isNeutral || !effectiveGrading.isNeutral {
            let cubeDim = (isPreview && isInteractive) ? 17 : 32
            image = ColorCubeEngine.apply(
                to: image,
                curves: effectiveCurves,
                hsl: state.hslMixer,
                grading: effectiveGrading,
                dimension: cubeDim
            )
            image = normalizeOrigin(image)
        }

        // 12. Custom imported .cube 3D LUT
        if let lut = activeLUT, let ref = state.activeLUT {
            image = CubeLUTParser.apply(lut: lut, to: image, intensity: ref.intensity)
            image = normalizeOrigin(image)
        }

        // 13. Movable subject-centered vignette
        if !state.movableVignette.isNeutral {
            image = StudioEffectsEngine.applyMovableVignette(to: image, vignette: state.movableVignette)
            image = normalizeOrigin(image)
        }

        // 14. Optics, Keystone Perspective, Lens Distortion & Tilt-Shift
        if !state.optics.isNeutral {
            image = StudioEffectsEngine.applyOptics(to: image, optics: state.optics)
            image = normalizeOrigin(image)
        }

        // 15. Geometry (rotation, flip, straighten, optional crop)
        image = applyGeometry(to: image, state: state, includeCrop: applyCrop)
        image = normalizeOrigin(image)

        // 16. Lossless multi-stage upscaling (2x / 4x)
        if state.upscaleFactor != .none {
            image = UpscalerEngine.upscale(
                image,
                factor: state.upscaleFactor,
                edgeRecovery: state.upscaleEdgeRecovery,
                isPreview: isPreview
            )
            image = normalizeOrigin(image)
        }

        // 17. Auto Ultra-HD optimal micro-contrast & optical edge finish
        if state.autoUHD.isEnabled {
            image = OptimalUHDEngine.applyOptimalFinishing(to: image, state: state.autoUHD)
            image = normalizeOrigin(image)
        }

        // 18. Optional Lightroom ruby-red gradient mask proof overlay (preview only)
        if isPreview, let proofKind = proofGradientMask {
            let proofMask: CIImage?
            switch proofKind {
            case .linear:
                proofMask = StudioEffectsEngine.makeLinearMask(for: state.linearGradientMask, extent: image.extent)
            case .radial:
                proofMask = StudioEffectsEngine.makeRadialMask(for: state.radialGradientMask, extent: image.extent)
            }
            if let proofMask {
                image = StudioEffectsEngine.applyMaskProofOverlay(to: image, mask: proofMask)
            }
        }

        return image
    }

    func renderUIImage(
        from ciImage: CIImage,
        colorSpace: CGColorSpace? = nil,
        scale: CGFloat = 1.0
    ) -> UIImage? {
        let extent = ciImage.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }
        let targetSpace = colorSpace ?? CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let cg = context.createCGImage(ciImage, from: extent, format: .RGBA8, colorSpace: targetSpace) else {
            return nil
        }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }

    /// Renders a compact thumbnail for a preset card.
    func renderPresetThumbnail(source: CIImage, preset: FilterPreset, maxSide: CGFloat = 160) -> UIImage? {
        var img = normalizeOrigin(source)
        let currentMax = max(img.extent.width, img.extent.height)
        if currentMax > maxSide, currentMax > 0 {
            let s = maxSide / currentMax
            img = img.transformed(by: CGAffineTransform(scaleX: s, y: s))
            img = normalizeOrigin(img)
        }
        var previewState = EditState()
        previewState.selectedPresetID = preset.id
        previewState.presetIntensity = 1.0
        img = applyColorAndTone(to: img, state: previewState)
        return renderUIImage(from: img)
    }

    /// Composites PencilKit drawing + Text/Sticker/Shape overlays onto the final rendered UIImage.
    func compositeOverlays(
        baseImage: UIImage,
        drawing: PKDrawing,
        overlays: [OverlayItem]
    ) -> UIImage {
        let hasDrawing = !drawing.bounds.isEmpty && !drawing.strokes.isEmpty
        guard hasDrawing || !overlays.isEmpty else { return baseImage }

        let size = baseImage.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            baseImage.draw(in: rect)

            // PencilKit drawing scaled uniformly from normalized unit bounds
            if hasDrawing {
                let drawingImage = drawing.image(from: drawing.bounds, scale: 1.0)
                // Drawing coordinates are normalized against canonical canvas space (0..1 -> stored by ViewModel with canvas size)
                drawingImage.draw(in: rect)
            }

            let cg = ctx.cgContext
            let shortSide = min(size.width, size.height)

            for item in overlays {
                cg.saveGState()
                let center = CGPoint(x: item.position.x * size.width, y: item.position.y * size.height)
                cg.translateBy(x: center.x, y: center.y)
                cg.rotate(by: CGFloat(item.rotationDegrees * .pi / 180.0))
                cg.scaleBy(x: item.scale, y: item.scale)
                cg.setAlpha(CGFloat(item.opacity))
                cg.setBlendMode(item.blendMode.cgMode)

                if item.hasShadow {
                    cg.setShadow(offset: CGSize(width: 0, height: 2), blur: shortSide * 0.015, color: UIColor.black.withAlphaComponent(0.55).cgColor)
                }

                switch item.kind {
                case .text:
                    let fontSize = max(18, shortSide * 0.075)
                    let font = item.fontStyle.uiFont(size: fontSize, weight: .bold)
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: item.uiColor
                    ]
                    let textString = NSAttributedString(string: item.text, attributes: attributes)
                    let textSize = textString.size()
                    let textRect = CGRect(x: -textSize.width / 2, y: -textSize.height / 2, width: textSize.width, height: textSize.height)
                    textString.draw(in: textRect)

                case .symbol:
                    let symbolSize = max(24, shortSide * 0.14)
                    let config = UIImage.SymbolConfiguration(pointSize: symbolSize, weight: .semibold)
                    if let sym = UIImage(systemName: item.symbolName, withConfiguration: config)?.withTintColor(item.uiColor, renderingMode: .alwaysOriginal) {
                        let symSize = sym.size
                        sym.draw(in: CGRect(x: -symSize.width / 2, y: -symSize.height / 2, width: symSize.width, height: symSize.height))
                    }

                case .shape:
                    drawShape(item.shapeType, in: cg, radius: max(24, shortSide * 0.10), color: item.uiColor, filled: item.isFilled, lineWidth: max(3, shortSide * 0.010))
                }

                cg.restoreGState()
            }
        }
    }

    /// Overload that properly maps a PKDrawing recorded in a specific view coordinate size onto the output image.
    func compositeOverlays(
        baseImage: UIImage,
        drawing: PKDrawing,
        drawingCanvasSize: CGSize,
        overlays: [OverlayItem]
    ) -> UIImage {
        let hasDrawing = !drawing.strokes.isEmpty && drawingCanvasSize.width > 1 && drawingCanvasSize.height > 1
        guard hasDrawing || !overlays.isEmpty else { return baseImage }

        let size = baseImage.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            baseImage.draw(in: rect)

            if hasDrawing {
                let scaleX = size.width / drawingCanvasSize.width
                let renderedDrawing = drawing.image(from: CGRect(origin: .zero, size: drawingCanvasSize), scale: max(1.0, scaleX))
                renderedDrawing.draw(in: rect)
            }

            let cg = ctx.cgContext
            let shortSide = min(size.width, size.height)

            for item in overlays {
                cg.saveGState()
                let center = CGPoint(x: item.position.x * size.width, y: item.position.y * size.height)
                cg.translateBy(x: center.x, y: center.y)
                cg.rotate(by: CGFloat(item.rotationDegrees * .pi / 180.0))
                cg.scaleBy(x: item.scale, y: item.scale)
                cg.setAlpha(CGFloat(item.opacity))
                cg.setBlendMode(item.blendMode.cgMode)

                if item.hasShadow {
                    cg.setShadow(offset: CGSize(width: 0, height: 2), blur: shortSide * 0.015, color: UIColor.black.withAlphaComponent(0.55).cgColor)
                }

                switch item.kind {
                case .text:
                    let fontSize = max(18, shortSide * 0.075)
                    let font = item.fontStyle.uiFont(size: fontSize, weight: .bold)
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: item.uiColor
                    ]
                    let textString = NSAttributedString(string: item.text, attributes: attributes)
                    let textSize = textString.size()
                    textString.draw(in: CGRect(x: -textSize.width / 2, y: -textSize.height / 2, width: textSize.width, height: textSize.height))

                case .symbol:
                    let symbolSize = max(24, shortSide * 0.14)
                    let config = UIImage.SymbolConfiguration(pointSize: symbolSize, weight: .semibold)
                    if let sym = UIImage(systemName: item.symbolName, withConfiguration: config)?.withTintColor(item.uiColor, renderingMode: .alwaysOriginal) {
                        let symSize = sym.size
                        sym.draw(in: CGRect(x: -symSize.width / 2, y: -symSize.height / 2, width: symSize.width, height: symSize.height))
                    }

                case .shape:
                    drawShape(item.shapeType, in: cg, radius: max(24, shortSide * 0.10), color: item.uiColor, filled: item.isFilled, lineWidth: max(3, shortSide * 0.010))
                }

                cg.restoreGState()
            }
        }
    }

    // MARK: - Private Pipeline Stages

    private func baseSourceImage(asset: LoadedImageAsset, state: EditState, isPreview: Bool) -> CIImage {
        guard let raw = asset.rawFilter else {
            return asset.baseCIImage
        }

        raw.isDraftModeEnabled = isPreview
        raw.boostAmount = Float(max(0, min(1, state.rawBoost)))
        raw.boostShadowAmount = Float(max(0, min(1, (state.rawShadowBias + 1) * 0.5)))

        if raw.isLocalToneMapSupported {
            raw.localToneMapAmount = Float(max(0, min(1, state.rawLocalToneMap)))
        }
        if raw.isLuminanceNoiseReductionSupported {
            raw.luminanceNoiseReductionAmount = Float(max(0, min(1, state.rawLuminanceNoise)))
        }
        if raw.isColorNoiseReductionSupported {
            raw.colorNoiseReductionAmount = Float(max(0, min(1, state.rawColorNoise)))
        }
        if raw.isDetailSupported {
            raw.detailAmount = Float(max(0, min(1, state.rawDetail)))
        }
        if raw.isLensCorrectionSupported {
            raw.isLensCorrectionEnabled = state.rawLensCorrection
        }

        return raw.outputImage ?? asset.baseCIImage
    }

    private func applyLocalMaskAdjustments(to image: CIImage, mask: CIImage, state: EditState) -> CIImage {
        let extent = image.extent
        let scaledMask: CIImage
        if mask.extent.size != extent.size && mask.extent.width > 0 && mask.extent.height > 0 {
            let sx = extent.width / mask.extent.width
            let sy = extent.height / mask.extent.height
            scaledMask = mask
                .transformed(by: CGAffineTransform(translationX: -mask.extent.origin.x, y: -mask.extent.origin.y))
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .cropped(to: extent)
        } else {
            scaledMask = mask.cropped(to: extent)
        }

        var result = image
        if !state.subjectMaskAdjustment.isNeutral {
            let adjustedSubject = applyLocalAdjustment(state.subjectMaskAdjustment, to: result)
            result = adjustedSubject.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: result,
                kCIInputMaskImageKey: scaledMask
            ]).cropped(to: extent)
        }
        if !state.backgroundMaskAdjustment.isNeutral {
            let adjustedBG = applyLocalAdjustment(state.backgroundMaskAdjustment, to: result)
            let inverseMask = scaledMask.applyingFilter("CIColorInvert").cropped(to: extent)
            result = adjustedBG.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: result,
                kCIInputMaskImageKey: inverseMask
            ]).cropped(to: extent)
        }
        return result
    }

    private func applyLocalAdjustment(_ adj: LocalMaskAdjustment, to input: CIImage) -> CIImage {
        var img = input
        if abs(adj.exposure) > 0.001 {
            img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: adj.exposure])
        }
        if abs(adj.contrast) > 0.001 || abs(adj.saturation) > 0.001 {
            img = img.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: max(0.25, 1.0 + adj.contrast * 0.55),
                kCIInputSaturationKey: max(0.0, 1.0 + adj.saturation)
            ])
        }
        if abs(adj.temperature) > 0.1 {
            img = img.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6500 - adj.temperature * 30.0, y: 0)
            ])
        }
        if abs(adj.vibrance) > 0.001 {
            img = img.applyingFilter("CIVibrance", parameters: ["inputAmount": adj.vibrance])
        }
        if abs(adj.clarity) > 0.001 {
            if adj.clarity > 0 {
                img = img.applyingFilter("CIUnsharpMask", parameters: [
                    kCIInputRadiusKey: 2.5,
                    kCIInputIntensityKey: adj.clarity * 0.7
                ])
            } else {
                img = img
                    .clampedToExtent()
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: abs(adj.clarity) * 4.5])
                    .cropped(to: input.extent)
            }
        }
        if adj.sharpness > 0.001 {
            img = img.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: adj.sharpness])
        }
        return img.cropped(to: input.extent)
    }

    private func applyBackgroundReplacement(to image: CIImage, mask: CIImage, state: EditState) -> CIImage {
        let extent = image.extent
        let scaledMask: CIImage
        if mask.extent.size != extent.size && mask.extent.width > 0 && mask.extent.height > 0 {
            let sx = extent.width / mask.extent.width
            let sy = extent.height / mask.extent.height
            scaledMask = mask
                .transformed(by: CGAffineTransform(translationX: -mask.extent.origin.x, y: -mask.extent.origin.y))
                .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
                .cropped(to: extent)
        } else {
            scaledMask = mask.cropped(to: extent)
        }

        let background: CIImage
        switch state.backgroundMode {
        case .original:
            return image
        case .transparent:
            background = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent)
        case .solidWhite:
            background = CIImage(color: .white).cropped(to: extent)
        case .solidBlack:
            background = CIImage(color: .black).cropped(to: extent)
        case .studioGray:
            background = CIImage(color: CIColor(red: 0.17, green: 0.18, blue: 0.21, alpha: 1)).cropped(to: extent)
        case .customColor:
            let ui = UIColor(hex: state.backgroundColorHex)
            background = CIImage(color: CIColor(color: ui)).cropped(to: extent)
        case .portraitBlur:
            background = image
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: state.backgroundBlurRadius])
                .cropped(to: extent)
        }

        return image.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: background,
            kCIInputMaskImageKey: scaledMask
        ]).cropped(to: extent)
    }

    private func applyColorAndTone(to input: CIImage, state: EditState) -> CIImage {
        var image = input
        let extent = input.extent
        let preset = FilterPreset.preset(for: state.selectedPresetID)
        let pMix = max(0, min(1, state.presetIntensity))

        // Combined parameters with active preset offset
        let totalExposure = state.exposure + (preset.id == FilterPreset.noneID ? 0 : preset.exposureOffset * pMix)
        let totalContrast = state.contrast + (preset.id == FilterPreset.noneID ? 0 : preset.contrastOffset * pMix)
        let totalSaturation = state.saturation + (preset.id == FilterPreset.noneID ? 0 : preset.saturationOffset * pMix)
        let totalVibrance = state.vibrance + (preset.id == FilterPreset.noneID ? 0 : preset.vibranceOffset * pMix)
        let totalTemp = state.temperature + (preset.id == FilterPreset.noneID ? 0 : preset.temperatureOffset * pMix)
        let totalFade = max(0, min(1, state.fade + (preset.id == FilterPreset.noneID ? 0 : preset.fadeOffset * pMix)))
        let totalVignette = state.vignette + (preset.id == FilterPreset.noneID ? 0 : preset.vignetteOffset * pMix)
        let totalGrain = max(0, min(1, state.grain + (preset.id == FilterPreset.noneID ? 0 : preset.grainOffset * pMix)))
        let isBW = state.blackAndWhite || (preset.forceBW && pMix > 0.45)

        // Apply built-in photographic preset filter first if present
        if let filterName = preset.ciFilterName, pMix > 0.001, let look = CIFilter(name: filterName) {
            look.setValue(image, forKey: kCIInputImageKey)
            if let looked = look.outputImage {
                if pMix >= 0.999 {
                    image = looked
                } else {
                    // Linear blend between original and preset output
                    image = blend(source: looked, over: image, alpha: CGFloat(pMix), extent: extent)
                }
            }
        }

        // Exposure
        if abs(totalExposure) > 0.001 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [
                kCIInputEVKey: totalExposure
            ])
        }

        // Highlights & Shadows
        if abs(state.highlights) > 0.001 || abs(state.shadows) > 0.001 {
            let hl = max(0, min(1, 1.0 + state.highlights)) // 1.0 = neutral
            let sh = max(-1, min(1, state.shadows))
            image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": hl,
                "inputShadowAmount": sh
            ])
        }

        // Whites / Blacks / Fade via Tone Curve
        if abs(state.whites) > 0.001 || abs(state.blacks) > 0.001 || totalFade > 0.001 {
            let blackLift = max(0, min(0.28, totalFade * 0.22 - min(0, state.blacks) * 0.08))
            let blackCrush = max(0, min(0.20, max(0, -state.blacks) * 0.14))
            let y0 = blackLift
            let x0 = blackCrush
            let y1 = max(0.05, min(0.45, 0.25 + state.blacks * 0.08 + totalFade * 0.08))
            let y3 = max(0.55, min(0.96, 0.75 + state.whites * 0.10))
            let y4 = max(0.75, min(1.0, 1.0 + min(0, state.whites) * 0.18 - totalFade * 0.04))

            image = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: x0, y: y0),
                "inputPoint1": CIVector(x: 0.25, y: y1),
                "inputPoint2": CIVector(x: 0.50, y: 0.50),
                "inputPoint3": CIVector(x: 0.75, y: y3),
                "inputPoint4": CIVector(x: 1.0, y: y4)
            ])
        }

        // Brightness, Contrast, Saturation
        if abs(state.brightness) > 0.001 || abs(totalContrast) > 0.001 || abs(totalSaturation) > 0.001 || isBW {
            let sat: Double = isBW ? 0.0 : max(0.0, 1.0 + totalSaturation)
            let con: Double = max(0.25, 1.0 + totalContrast * 0.55)
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: state.brightness * 0.35,
                kCIInputContrastKey: con,
                kCIInputSaturationKey: sat
            ])
        }

        // Gamma
        if abs(state.gamma) > 0.001 {
            let power = max(0.4, min(2.2, pow(2.0, -state.gamma * 0.65)))
            image = image.applyingFilter("CIGammaAdjust", parameters: [
                "inputPower": power
            ])
        }

        // Temperature & Tint (White Balance)
        if abs(totalTemp) > 0.1 || abs(state.tint) > 0.1 {
            let neutral = CIVector(x: 6500, y: 0)
            let target = CIVector(
                x: 6500 - totalTemp * 30.0,
                y: state.tint * 1.1
            )
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": neutral,
                "inputTargetNeutral": target
            ])
        }

        // Vibrance
        if abs(totalVibrance) > 0.001 && !isBW {
            image = image.applyingFilter("CIVibrance", parameters: [
                "inputAmount": totalVibrance
            ])
        }

        // Hue
        if abs(state.hue) > 0.1 && !isBW {
            image = image.applyingFilter("CIHueAdjust", parameters: [
                kCIInputAngleKey: state.hue * .pi / 180.0
            ])
        }

        // Noise Reduction
        if state.noiseReduction > 0.001 {
            image = image.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": state.noiseReduction * 0.04,
                "inputSharpness": 0.4
            ])
        }

        // Clarity (local micro-contrast)
        if abs(state.clarity) > 0.001 {
            if state.clarity > 0 {
                image = image.applyingFilter("CIUnsharpMask", parameters: [
                    kCIInputRadiusKey: 2.8,
                    kCIInputIntensityKey: state.clarity * 0.75
                ])
            } else {
                let soft = image
                    .clampedToExtent()
                    .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: abs(state.clarity) * 6.0])
                    .cropped(to: extent)
                image = blend(source: soft, over: image, alpha: CGFloat(abs(state.clarity) * 0.45), extent: extent)
            }
        }

        // Sharpen Luminance
        if state.sharpness > 0.001 {
            image = image.applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: state.sharpness
            ])
        }

        // Bloom
        if state.bloom > 0.001 {
            image = image
                .applyingFilter("CIBloom", parameters: [
                    kCIInputRadiusKey: 12.0,
                    kCIInputIntensityKey: state.bloom * 0.65
                ])
                .cropped(to: extent)
        }

        // Vignette
        if abs(totalVignette) > 0.001 {
            image = image.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: totalVignette * 1.4,
                kCIInputRadiusKey: 1.6
            ])
        }

        // Film Grain
        if totalGrain > 0.001 {
            if let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: extent) {
                let monoGrain = noise.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputGVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputBVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: totalGrain * 0.22),
                    "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
                ])
                image = monoGrain.applyingFilter("CISoftLightBlendMode", parameters: [
                    kCIInputBackgroundImageKey: image
                ]).cropped(to: extent)
            }
        }

        return image.cropped(to: extent)
    }

    private func applyGeometry(to input: CIImage, state: EditState, includeCrop: Bool) -> CIImage {
        var image = input

        // Flips
        if state.flipHorizontal || state.flipVertical {
            let ext = image.extent
            var transform = CGAffineTransform(translationX: ext.midX, y: ext.midY)
            transform = transform.scaledBy(x: state.flipHorizontal ? -1 : 1, y: state.flipVertical ? -1 : 1)
            transform = transform.translatedBy(x: -ext.midX, y: -ext.midY)
            image = image.transformed(by: transform)
            image = normalizeOrigin(image)
        }

        // 90° clockwise quarter turns (CoreImage Y-up means CW is negative radians)
        let turns = ((state.quarterTurns % 4) + 4) % 4
        if turns != 0 {
            let angle = -CGFloat(turns) * (.pi / 2.0)
            image = image.transformed(by: CGAffineTransform(rotationAngle: angle))
            image = normalizeOrigin(image)
        }

        // Straighten angle (-45° ... +45°) with auto-inscribed zoom so no black corners appear
        if abs(state.straightenDegrees) > 0.05 {
            let originalSize = image.extent.size
            let rad = CGFloat(-state.straightenDegrees * .pi / 180.0)
            let rotated = image.transformed(by: CGAffineTransform(rotationAngle: rad))
            let absCos = abs(cos(rad))
            let absSin = abs(sin(rad))
            let w = originalSize.width
            let h = originalSize.height
            let scaleX = (w * absCos + h * absSin) / max(1, w)
            let scaleY = (w * absSin + h * absCos) / max(1, h)
            let scale = max(scaleX, scaleY)
            let center = CGPoint(x: rotated.extent.midX, y: rotated.extent.midY)
            let inscribed = CGRect(
                x: center.x - w / (2 * scale),
                y: center.y - h / (2 * scale),
                width: w / scale,
                height: h / scale
            )
            image = rotated.cropped(to: inscribed)
            image = normalizeOrigin(image)
        }

        // Normalized crop rect (top-left origin -> CoreImage bottom-left origin)
        if includeCrop && !state.cropRect.isFull {
            let ext = image.extent
            let r = state.cropRect.cgRect
            let ciRect = CGRect(
                x: ext.minX + r.minX * ext.width,
                y: ext.maxY - r.maxY * ext.height,
                width: max(8, r.width * ext.width),
                height: max(8, r.height * ext.height)
            ).intersection(ext)
            if !ciRect.isEmpty {
                image = image.cropped(to: ciRect)
            }
        }

        return image
    }

    private func normalizeOrigin(_ image: CIImage) -> CIImage {
        let origin = image.extent.origin
        if abs(origin.x) < 0.01 && abs(origin.y) < 0.01 {
            return image
        }
        return image.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    private func blend(source: CIImage, over background: CIImage, alpha: CGFloat, extent: CGRect) -> CIImage {
        let alphaSource = source.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
        return alphaSource.applyingFilter("CISourceOverCompositing", parameters: [
            kCIInputBackgroundImageKey: background
        ]).cropped(to: extent)
    }

    private func drawShape(_ shape: OverlayShapeType, in cg: CGContext, radius: CGFloat, color: UIColor, filled: Bool, lineWidth: CGFloat) {
        let rect = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
        cg.setStrokeColor(color.cgColor)
        cg.setFillColor(color.cgColor)
        cg.setLineWidth(lineWidth)
        cg.setLineJoin(.round)
        cg.setLineCap(.round)

        switch shape {
        case .rectangle:
            let r = CGRect(x: -radius * 1.15, y: -radius * 0.78, width: radius * 2.3, height: radius * 1.56)
            if filled { cg.fill(r) } else { cg.stroke(r) }
        case .roundedRect:
            let r = CGRect(x: -radius * 1.15, y: -radius * 0.78, width: radius * 2.3, height: radius * 1.56)
            let path = UIBezierPath(roundedRect: r, cornerRadius: radius * 0.25)
            if filled { path.fill() } else { path.stroke() }
        case .circle:
            if filled { cg.fillEllipse(in: rect) } else { cg.strokeEllipse(in: rect) }
        case .arrow:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: -radius * 0.85, y: radius * 0.85))
            p.addLine(to: CGPoint(x: radius * 0.8, y: -radius * 0.8))
            p.move(to: CGPoint(x: radius * 0.15, y: -radius * 0.8))
            p.addLine(to: CGPoint(x: radius * 0.8, y: -radius * 0.8))
            p.addLine(to: CGPoint(x: radius * 0.8, y: -radius * 0.15))
            p.lineWidth = lineWidth * 1.4
            p.stroke()
        case .star:
            let path = UIBezierPath()
            for i in 0..<10 {
                let angle = CGFloat(i) * (.pi / 5.0) - (.pi / 2.0)
                let dist = (i % 2 == 0) ? radius : radius * 0.45
                let pt = CGPoint(x: cos(angle) * dist, y: sin(angle) * dist)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.close()
            if filled { path.fill() } else { path.stroke() }
        case .badge:
            let path = UIBezierPath()
            let points = 16
            for i in 0..<(points * 2) {
                let angle = CGFloat(i) * (.pi / CGFloat(points))
                let dist = (i % 2 == 0) ? radius : radius * 0.82
                let pt = CGPoint(x: cos(angle) * dist, y: sin(angle) * dist)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.close()
            if filled { path.fill() } else { path.stroke() }
        }
    }
}
