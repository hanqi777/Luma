import CoreImage

enum ImageEnhancementPipeline {
    static func applyPreviewQuality(to image: CIImage) -> CIImage {
        let extent = image.extent
        return image
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.36
            ])
            .cropped(to: extent)
    }

    static func applyMaximumQuality(to image: CIImage) -> CIImage {
        let extent = image.extent
        return image
            .applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": 0.016,
                "inputSharpness": 0.78
            ])
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.64
            ])
            .applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: 0.34,
                kCIInputIntensityKey: 0.46
            ])
            .cropped(to: extent)
    }
}
