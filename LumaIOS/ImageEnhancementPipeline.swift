import CoreImage

enum ImageEnhancementPipeline {
    static func applyPreviewQuality(to image: CIImage) -> CIImage {
        let extent = image.extent
        return image
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.42
            ])
            .cropped(to: extent)
    }

    static func applyMaximumQuality(to image: CIImage) -> CIImage {
        let extent = image.extent
        return image
            .applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": 0.010,
                "inputSharpness": 0.92
            ])
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.82
            ])
            .applyingFilter("CIUnsharpMask", parameters: [
                kCIInputRadiusKey: 0.52,
                kCIInputIntensityKey: 0.72
            ])
            .cropped(to: extent)
    }
}
