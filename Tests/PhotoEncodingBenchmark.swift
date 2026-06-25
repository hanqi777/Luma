import CoreGraphics
import CoreImage
import Foundation
import ImageIO

private func makeImage(width: Int, height: Int) -> CGImage {
    let bytesPerPixel = 4
    let bytesPerRow = width * bytesPerPixel
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)

    for y in 0..<height {
        for x in 0..<width {
            let offset = y * bytesPerRow + x * bytesPerPixel
            pixels[offset] = UInt8((x * 255) / max(1, width - 1))
            pixels[offset + 1] = UInt8((y * 255) / max(1, height - 1))
            pixels[offset + 2] = UInt8((x + y) & 0xff)
            pixels[offset + 3] = 255
        }
    }

    let provider = CGDataProvider(data: Data(pixels) as CFData)!
    return CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
    )!
}

private func encode(_ image: CGImage, typeIdentifier: String, quality: Double? = nil) -> (seconds: Double, bytes: Int) {
    let start = CFAbsoluteTimeGetCurrent()
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, typeIdentifier as CFString, 1, nil)!
    if let quality {
        CGImageDestinationAddImage(destination, image, [
            kCGImageDestinationLossyCompressionQuality: quality
        ] as CFDictionary)
    } else {
        CGImageDestinationAddImage(destination, image, nil)
    }
    precondition(CGImageDestinationFinalize(destination))
    return (CFAbsoluteTimeGetCurrent() - start, data.length)
}

private func encodeDirectlyWithCoreImage(_ image: CGImage) -> (seconds: Double, bytes: Int)? {
    let ciImage = CIImage(cgImage: image)
    let context = CIContext(options: [
        .cacheIntermediates: false,
        .workingColorSpace: CGColorSpaceCreateDeviceRGB(),
        .outputColorSpace: CGColorSpaceCreateDeviceRGB()
    ])
    let options: [CIImageRepresentationOption: Any] = [
        CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): PhotoExportEncoding.compressionQuality
    ]

    let start = CFAbsoluteTimeGetCurrent()
    guard let data = context.jpegRepresentation(
        of: ciImage,
        colorSpace: CGColorSpaceCreateDeviceRGB(),
        options: options
    ) else { return nil }
    return (CFAbsoluteTimeGetCurrent() - start, data.count)
}

@main
private enum PhotoEncodingBenchmark {
    static func main() {
        let image = makeImage(width: 4032, height: 3024)
        let jpeg = encode(
            image,
            typeIdentifier: PhotoExportEncoding.uniformTypeIdentifier,
            quality: PhotoExportEncoding.compressionQuality
        )
        let directJPEG = encodeDirectlyWithCoreImage(image)
        let png = encode(image, typeIdentifier: "public.png")

        print(String(format: "JPEG %.3fs %.2fMB", jpeg.seconds, Double(jpeg.bytes) / 1_048_576))
        if let directJPEG {
            print(String(format: "CI   %.3fs %.2fMB", directJPEG.seconds, Double(directJPEG.bytes) / 1_048_576))
        } else {
            print("CI   unavailable for this synthetic input")
        }
        print(String(format: "PNG  %.3fs %.2fMB", png.seconds, Double(png.bytes) / 1_048_576))

        guard jpeg.seconds < 1.5 else {
            print("FAIL: JPEG encoding exceeded 1.5s")
            exit(1)
        }
    }
}
