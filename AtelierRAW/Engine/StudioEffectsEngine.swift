import CoreImage
import CoreGraphics
import UIKit

/// Studio v3.0 GPU effects engine:
/// - Linear & Radial Lightroom-style gradient masks (+ ruby-red proof overlay)
/// - Keystone perspective correction & radial lens distortion
/// - Tilt-Shift miniature directional blur
/// - CineStill-style warm highlight Halation
/// - Subject cutout rim outline & studio drop shadow
/// - Double exposure photo blending
enum StudioEffectsEngine {
    // MARK: - Gradient Masks

    static func makeLinearMask(for state: LinearGradientMaskState, extent: CGRect) -> CIImage? {
        let p0 = CIVector(
            x: extent.minX + state.startPoint.x * extent.width,
            y: extent.maxY - state.startPoint.y * extent.height
        )
        let p1 = CIVector(
            x: extent.minX + state.endPoint.x * extent.width,
            y: extent.maxY - state.endPoint.y * extent.height
        )
        let c0 = state.invert ? CIColor(red: 0, green: 0, blue: 0, alpha: 1) : CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let c1 = state.invert ? CIColor(red: 1, green: 1, blue: 1, alpha: 1) : CIColor(red: 0, green: 0, blue: 0, alpha: 1)

        guard let filter = CIFilter(name: "CILinearGradient") else { return nil }
        filter.setValue(p0, forKey: "inputPoint0")
        filter.setValue(p1, forKey: "inputPoint1")
        filter.setValue(c0, forKey: "inputColor0")
        filter.setValue(c1, forKey: "inputColor1")
        return filter.outputImage?.cropped(to: extent)
    }

    static func makeRadialMask(for state: RadialGradientMaskState, extent: CGRect) -> CIImage? {
        let shortSide = min(extent.width, extent.height)
        let outerRadius = max(8.0, CGFloat(state.radius) * shortSide)
        let innerRadius = max(0.0, outerRadius * CGFloat(max(0.05, 1.0 - state.feather)))
        let center = CIVector(
            x: extent.minX + state.center.x * extent.width,
            y: extent.maxY - state.center.y * extent.height
        )
        let innerColor = state.invert ? CIColor(red: 0, green: 0, blue: 0, alpha: 1) : CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let outerColor = state.invert ? CIColor(red: 1, green: 1, blue: 1, alpha: 1) : CIColor(red: 0, green: 0, blue: 0, alpha: 1)

        guard let filter = CIFilter(name: "CIRadialGradient") else { return nil }
        filter.setValue(center, forKey: "inputCenter")
        filter.setValue(innerRadius, forKey: "inputRadius0")
        filter.setValue(outerRadius, forKey: "inputRadius1")
        filter.setValue(innerColor, forKey: "inputColor0")
        filter.setValue(outerColor, forKey: "inputColor1")
        return filter.outputImage?.cropped(to: extent)
    }

    /// Tints the active gradient mask region translucent ruby red (Lightroom mask visualization).
    static func applyMaskProofOverlay(to image: CIImage, mask: CIImage) -> CIImage {
        let extent = image.extent
        let ruby = CIImage(color: CIColor(red: 0.96, green: 0.16, blue: 0.28, alpha: 0.44)).cropped(to: extent)
        let maskedRuby = ruby.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent),
            kCIInputMaskImageKey: mask.cropped(to: extent)
        ])
        return maskedRuby.applyingFilter("CISourceOverCompositing", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: extent)
    }

    // MARK: - Perspective Keystone & Lens Distortion

    static func applyOptics(to input: CIImage, optics: OpticsState) -> CIImage {
        var image = input
        let extent = image.extent
        let w = extent.width
        let h = extent.height
        guard w > 4, h > 4 else { return input }

        // 1. Keystone vertical / horizontal via CIPerspectiveTransform
        if abs(optics.perspectiveVertical) > 0.003 || abs(optics.perspectiveHorizontal) > 0.003 {
            let vShift = CGFloat(optics.perspectiveVertical) * w * 0.18
            let hShift = CGFloat(optics.perspectiveHorizontal) * h * 0.18

            let tl = CGPoint(x: extent.minX + max(0, vShift), y: extent.maxY - max(0, -hShift))
            let tr = CGPoint(x: extent.maxX - max(0, vShift), y: extent.maxY - max(0, hShift))
            let bl = CGPoint(x: extent.minX + max(0, -vShift), y: extent.minY + max(0, -hShift))
            let br = CGPoint(x: extent.maxX - max(0, -vShift), y: extent.minY + max(0, hShift))

            if let persp = CIFilter(name: "CIPerspectiveTransform") {
                persp.setValue(image, forKey: kCIInputImageKey)
                persp.setValue(CIVector(cgPoint: tl), forKey: "inputTopLeft")
                persp.setValue(CIVector(cgPoint: tr), forKey: "inputTopRight")
                persp.setValue(CIVector(cgPoint: bl), forKey: "inputBottomLeft")
                persp.setValue(CIVector(cgPoint: br), forKey: "inputBottomRight")
                if let transformed = persp.outputImage {
                    // Subtle inscribed crop so no transparent wedge edges show
                    let insetX = abs(vShift) * 0.92
                    let insetY = abs(hShift) * 0.92
                    let safeRect = extent.insetBy(dx: min(w * 0.2, insetX), dy: min(h * 0.2, insetY))
                    image = transformed.cropped(to: safeRect)
                    image = image.transformed(by: CGAffineTransform(translationX: -image.extent.origin.x, y: -image.extent.origin.y))
                }
            }
        }

        // 2. Radial lens distortion (barrel / pincushion)
        if abs(optics.lensDistortion) > 0.003 {
            let curExtent = image.extent
            let center = CIVector(x: curExtent.midX, y: curExtent.midY)
            let radius = hypot(curExtent.width, curExtent.height) * 0.58
            if let bump = CIFilter(name: "CIBumpDistortion") {
                bump.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
                bump.setValue(center, forKey: kCIInputCenterKey)
                bump.setValue(radius, forKey: kCIInputRadiusKey)
                bump.setValue(optics.lensDistortion * 0.45, forKey: kCIInputScaleKey)
                if let out = bump.outputImage {
                    image = out.cropped(to: curExtent)
                }
            }
        }

        // 3. Tilt-Shift miniature blur via CIMaskedVariableBlur
        if optics.tiltShiftEnabled && optics.tiltShiftBlurRadius > 0.5 {
            let curExtent = image.extent
            let focusY = curExtent.maxY - CGFloat(optics.tiltShiftCenterY) * curExtent.height
            let halfBand = max(8.0, CGFloat(optics.tiltShiftBandWidth) * curExtent.height)
            let fade = max(12.0, curExtent.height * 0.22)

            let topMask = CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: curExtent.midX, y: focusY + halfBand + fade),
                "inputPoint1": CIVector(x: curExtent.midX, y: focusY + halfBand),
                "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            ])?.outputImage?.cropped(to: curExtent)

            let bottomMask = CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: curExtent.midX, y: focusY - halfBand - fade),
                "inputPoint1": CIVector(x: curExtent.midX, y: focusY - halfBand),
                "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            ])?.outputImage?.cropped(to: curExtent)

            if let t = topMask, let b = bottomMask {
                let combinedMask = t.applyingFilter("CIMaximumCompositing", parameters: [
                    kCIInputBackgroundImageKey: b
                ]).cropped(to: curExtent)

                if let blur = CIFilter(name: "CIMaskedVariableBlur") {
                    blur.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
                    blur.setValue(combinedMask, forKey: "inputMask")
                    blur.setValue(optics.tiltShiftBlurRadius, forKey: kCIInputRadiusKey)
                    if let out = blur.outputImage {
                        image = out.cropped(to: curExtent)
                    }
                }
            }
        }

        return image
    }

    // MARK: - CineStill-Style Highlight Halation

    static func applyHalation(to image: CIImage, intensity: Double) -> CIImage {
        let k = max(0.0, min(1.0, intensity))
        guard k > 0.01 else { return image }
        let extent = image.extent

        // Isolate brightest highlights (> ~0.78 luminance)
        let highlights = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 3.2, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 2.2, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1.4, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: -2.4, y: -1.8, z: -1.3, w: 0)
        ]).applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
        let tinted = highlights
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1.0 * k, y: 0.25 * k, z: 0, w: 0),
                "inputGVector": CIVector(x: 0.22 * k, y: 0.12 * k, z: 0, w: 0),
                "inputBVector": CIVector(x: 0.04 * k, y: 0.02 * k, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(10, min(42, min(extent.width, extent.height) * 0.026))])
            .cropped(to: extent)

        return tinted.applyingFilter("CIScreenBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ]).cropped(to: extent)
    }

    // MARK: - Studio Subject Cutout Rim Outline & Drop Shadow

    static func applySubjectStudioStyling(
        cutout: CIImage,
        mask: CIImage,
        background: CIImage,
        creative: CreativeStudioState
    ) -> CIImage {
        let extent = cutout.extent
        let shortSide = min(extent.width, extent.height)
        var base = background

        // Soft studio drop shadow
        if creative.subjectDropShadow > 0.005 {
            let shadowOffset = max(6, shortSide * 0.018)
            let shadowMask = mask
                .transformed(by: CGAffineTransform(translationX: shadowOffset * 0.4, y: -shadowOffset))
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(10, shortSide * 0.032)])
                .cropped(to: extent)
            let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: CGFloat(creative.subjectDropShadow * 0.72))).cropped(to: extent)
            let shadowLayer = black.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent),
                kCIInputMaskImageKey: shadowMask
            ]).cropped(to: extent)
            base = shadowLayer.applyingFilter("CISourceOverCompositing", parameters: [
                kCIInputBackgroundImageKey: base
            ]).cropped(to: extent)
        }

        // Solid sticker / studio rim outline around subject
        if creative.subjectOutlineWidth > 0.001 {
            let radius = max(2, shortSide * CGFloat(creative.subjectOutlineWidth))
            let dilated = mask
                .clampedToExtent()
                .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: radius])
                .cropped(to: extent)
            let outlineUI = UIColor(hex: creative.subjectOutlineColorHex)
            let outlineColor = CIImage(color: CIColor(color: outlineUI)).cropped(to: extent)
            let outlineLayer = outlineColor.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent),
                kCIInputMaskImageKey: dilated
            ]).cropped(to: extent)
            base = outlineLayer.applyingFilter("CISourceOverCompositing", parameters: [
                kCIInputBackgroundImageKey: base
            ]).cropped(to: extent)
        }

        // Place sharp subject on top
        return cutout.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: base,
            kCIInputMaskImageKey: mask
        ]).cropped(to: extent)
    }

    // MARK: - Double Exposure Blending

    static func applyDoubleExposure(
        base: CIImage,
        overlay: CIImage,
        opacity: Double,
        blendMode: OverlayBlendMode
    ) -> CIImage {
        let k = max(0.0, min(1.0, opacity))
        guard k > 0.005 else { return base }
        let extent = base.extent
        guard overlay.extent.width > 1, overlay.extent.height > 1 else { return base }

        // Aspect-fill overlay onto base extent
        let scaleX = extent.width / overlay.extent.width
        let scaleY = extent.height / overlay.extent.height
        let scale = max(scaleX, scaleY)
        let scaled = overlay
            .transformed(by: CGAffineTransform(translationX: -overlay.extent.origin.x, y: -overlay.extent.origin.y))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let offsetX = extent.midX - scaled.extent.midX
        let offsetY = extent.midY - scaled.extent.midY
        let centered = scaled.transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY)).cropped(to: extent)

        let filterName: String
        switch blendMode {
        case .normal: filterName = "CISourceOverCompositing"
        case .multiply: filterName = "CIMultiplyBlendMode"
        case .screen: filterName = "CIScreenBlendMode"
        case .overlay: filterName = "CIOverlayBlendMode"
        case .softLight: filterName = "CISoftLightBlendMode"
        }

        let blended = centered.applyingFilter(filterName, parameters: [
            kCIInputBackgroundImageKey: base
        ]).cropped(to: extent)

        if k >= 0.999 {
            return blended
        }
        let faded = blended.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(k)),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
        return faded.applyingFilter("CISourceOverCompositing", parameters: [
            kCIInputBackgroundImageKey: base
        ]).cropped(to: extent)
    }

    // MARK: - Dehaze (Atmospheric Contrast Recovery)

    static func applyDehaze(to image: CIImage, amount: Double) -> CIImage {
        let k = max(-1.0, min(1.0, amount))
        guard abs(k) > 0.005 else { return image }
        let extent = image.extent

        if k > 0 {
            // Cut haze: gently deepen black floor, boost local mid-contrast & restore lost chroma
            let blackLift = max(0.0, min(0.18, k * 0.14))
            var out = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: blackLift * 0.7, y: 0.0),
                "inputPoint1": CIVector(x: 0.25, y: max(0.08, 0.25 - k * 0.06)),
                "inputPoint2": CIVector(x: 0.50, y: 0.50 - k * 0.02),
                "inputPoint3": CIVector(x: 0.75, y: min(0.92, 0.75 + k * 0.03)),
                "inputPoint4": CIVector(x: 1.0, y: 1.0)
            ])
            out = out.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: 1.0 + k * 0.26,
                kCIInputSaturationKey: 1.0 + k * 0.22
            ])
            out = out.applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: 14.0,
                kCIInputIntensityKey: k * 0.24
            ])
            return out.cropped(to: extent)
        } else {
            // Negative dehaze: add dreamy atmospheric fog / lifted blacks
            let fog = abs(k)
            return image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0.0, y: fog * 0.24),
                "inputPoint1": CIVector(x: 0.25, y: 0.25 + fog * 0.12),
                "inputPoint2": CIVector(x: 0.50, y: 0.50 + fog * 0.05),
                "inputPoint3": CIVector(x: 0.75, y: 0.75 + fog * 0.02),
                "inputPoint4": CIVector(x: 1.0, y: 1.0)
            ]).applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: max(0.65, 1.0 - fog * 0.24),
                kCIInputSaturationKey: max(0.65, 1.0 - fog * 0.18)
            ]).cropped(to: extent)
        }
    }

    // MARK: - Movable Subject-Centered Vignette

    static func applyMovableVignette(to image: CIImage, vignette: MovableVignetteState) -> CIImage {
        guard !vignette.isNeutral else { return image }
        let extent = image.extent
        let shortSide = min(extent.width, extent.height)
        let center = CIVector(
            x: extent.minX + vignette.centerX * extent.width,
            y: extent.maxY - vignette.centerY * extent.height
        )
        let radius = max(12.0, shortSide * CGFloat(vignette.radius))

        guard let filter = CIFilter(name: "CIVignetteEffect") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(center, forKey: kCIInputCenterKey)
        filter.setValue(vignette.intensity * 1.35, forKey: kCIInputIntensityKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        filter.setValue(vignette.softness, forKey: "inputFalloff")
        return filter.outputImage?.cropped(to: extent) ?? image
    }
}
