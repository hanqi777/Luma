import CoreImage
import UIKit

enum ImageEnhancementPipeline {
    static func apply(to image: CIImage, config: BeautyConfig) -> CIImage {
        var output = image

        if config.faceSlimming > 0 {
            output = applyFaceSlimming(to: output, amount: CGFloat(config.faceSlimming))
        }

        if config.smoothing > 0 {
            output = applySmoothing(to: output, amount: CGFloat(config.smoothing))
        }

        if config.whitening > 0 {
            output = output
                .applyingFilter("CIExposureAdjust", parameters: [
                    kCIInputEVKey: CGFloat(config.whitening) * 0.42
                ])
                .applyingFilter("CIColorControls", parameters: [
                    kCIInputBrightnessKey: CGFloat(config.whitening) * 0.028,
                    kCIInputSaturationKey: 1 - CGFloat(config.whitening) * 0.08
                ])
        }

        if config.sharpness > 0 {
            output = applySharpness(to: output, amount: CGFloat(config.sharpness))
        }

        return output
    }

    private static func applySmoothing(to image: CIImage, amount: CGFloat) -> CIImage {
        let radius = max(image.extent.width, image.extent.height) * (0.0015 + amount * 0.0022)
        let blurred = image
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: image.extent)

        let opacity = min(0.20, amount * 0.9)
        let overlay = blurred.applyingFilter("CIColorMatrix", parameters: [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
        ])

        return overlay.composited(over: image)
    }

    private static func applyFaceSlimming(to image: CIImage, amount: CGFloat) -> CIImage {
        let width = image.extent.width
        let height = image.extent.height
        let radius = min(width, height) * 0.34
        let scale = -amount * 0.34

        let left = CIVector(x: image.extent.midX - width * 0.17, y: image.extent.midY + height * 0.03)
        let right = CIVector(x: image.extent.midX + width * 0.17, y: image.extent.midY + height * 0.03)

        let leftPinch = image.applyingFilter("CIPinchDistortion", parameters: [
            kCIInputCenterKey: left,
            kCIInputRadiusKey: radius,
            kCIInputScaleKey: scale
        ])

        return leftPinch.applyingFilter("CIPinchDistortion", parameters: [
            kCIInputCenterKey: right,
            kCIInputRadiusKey: radius,
            kCIInputScaleKey: scale
        ])
    }

    private static func applySharpness(to image: CIImage, amount: CGFloat) -> CIImage {
        image
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.48 + amount * 1.1
            ])
            .applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: 1.0,
                kCIInputIntensityKey: 0.42 + amount * 0.52
            ])
    }
}
