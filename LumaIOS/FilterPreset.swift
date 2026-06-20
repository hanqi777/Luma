import CoreImage
import UIKit

struct FilterPreset: Equatable {
    let id: String
    let title: String
    let gradient: [UIColor]
    let color: FilterColor
    let effects: FilterEffects

    static func == (lhs: FilterPreset, rhs: FilterPreset) -> Bool {
        lhs.id == rhs.id
    }

    func apply(to image: CIImage, intensity: Float) -> CIImage {
        let amount = CGFloat(max(-1, min(2, intensity)))
        let strength = max(0, amount)
        var output = image

        output = output.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 1 + CGFloat(color.saturation - 1) * amount,
            kCIInputBrightnessKey: CGFloat(color.brightness) * amount,
            kCIInputContrastKey: max(0.4, 1 + CGFloat(color.contrast) * amount)
        ])

        if color.temperature != 0 {
            output = output.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500 - CGFloat(color.temperature) * 3900 * amount, y: CGFloat(color.tint) * 130 * amount),
                "inputTargetNeutral": CIVector(x: 6500, y: 0)
            ])
        }

        if effects.mono > 0 {
            let mono = output.applyingFilter("CIPhotoEffectMono")
            output = blend(mono, over: output, opacity: min(1, CGFloat(effects.mono) * strength))
        }

        if effects.sepia > 0 {
            let sepia = output.applyingFilter("CISepiaTone", parameters: [
                kCIInputIntensityKey: CGFloat(effects.sepia) * strength
            ])
            output = blend(sepia, over: output, opacity: min(1, CGFloat(effects.sepia) * strength))
        }

        if effects.blur > 0 {
            let blurred = output
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: CGFloat(effects.blur) * 10 * strength
                ])
                .cropped(to: output.extent)
            output = blend(blurred, over: output, opacity: min(0.24, CGFloat(effects.blur) * strength))
        }

        if effects.fisheye > 0 {
            output = output.applyingFilter("CIBumpDistortion", parameters: [
                kCIInputCenterKey: CIVector(x: output.extent.midX, y: output.extent.midY),
                kCIInputRadiusKey: min(output.extent.width, output.extent.height) * 0.56,
                kCIInputScaleKey: CGFloat(effects.fisheye) * strength
            ])
        }

        if effects.colorShift > 0 {
            let shift = CGFloat(effects.colorShift) * strength * 420
            let shifted = output
                .transformed(by: CGAffineTransform(translationX: shift, y: 0))
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 0.32, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0.32, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.45)
                ])
            output = shifted.composited(over: output).cropped(to: output.extent)
        }

        if color.bloom > 0 {
            output = output.applyingFilter("CIBloom", parameters: [
                kCIInputIntensityKey: CGFloat(color.bloom) * strength,
                kCIInputRadiusKey: min(output.extent.width, output.extent.height) * 0.012
            ])
        }

        if effects.lightLeak > 0 {
            output = applyLightLeak(to: output, amount: CGFloat(effects.lightLeak) * strength)
        }

        if effects.mirror > 0 {
            output = applyMirror(to: output, amount: CGFloat(effects.mirror) * strength)
        }

        if effects.vignette > 0 || color.vignette > 0 {
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: (CGFloat(effects.vignette) + CGFloat(color.vignette)) * strength,
                kCIInputRadiusKey: 1.15
            ])
        }

        let filtered = output
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: max(0, 0.18 + 0.18 * strength)
            ])
            .cropped(to: image.extent)
        return filtered.cropped(to: image.extent)
    }

    private func blend(_ overlay: CIImage, over base: CIImage, opacity: CGFloat) -> CIImage {
        let alpha = overlay.applyingFilter("CIColorMatrix", parameters: [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
        ])
        return alpha.composited(over: base).cropped(to: base.extent)
    }

    private func applyLightLeak(to image: CIImage, amount: CGFloat) -> CIImage {
        let gradient = CIFilter(name: "CIRadialGradient")
        gradient?.setValue(CIVector(x: image.extent.maxX * 0.9, y: image.extent.maxY * 0.78), forKey: kCIInputCenterKey)
        gradient?.setValue(max(image.extent.width, image.extent.height) * 0.02, forKey: "inputRadius0")
        gradient?.setValue(max(image.extent.width, image.extent.height) * (0.18 + amount * 0.35), forKey: "inputRadius1")
        gradient?.setValue(CIColor(red: 1, green: 0.72, blue: 0.34, alpha: amount * 0.78), forKey: "inputColor0")
        gradient?.setValue(CIColor(red: 1, green: 0.26, blue: 0.48, alpha: 0), forKey: "inputColor1")
        let leak = gradient?.outputImage?.cropped(to: image.extent) ?? image
        return leak.composited(over: image).cropped(to: image.extent)
    }

    private func applyMirror(to image: CIImage, amount: CGFloat) -> CIImage {
        let extent = image.extent
        let leftRect = CGRect(x: extent.minX, y: extent.minY, width: extent.width / 2, height: extent.height)
        let left = image.cropped(to: leftRect)
        let mirrored = left
            .transformed(by: CGAffineTransform(scaleX: -1, y: 1))
            .transformed(by: CGAffineTransform(translationX: extent.width + extent.minX * 2, y: 0))
            .cropped(to: CGRect(x: extent.midX, y: extent.minY, width: extent.width / 2, height: extent.height))

        return blend(left.composited(over: mirrored), over: image, opacity: min(1, amount)).cropped(to: extent)
    }

}

struct FilterColor {
    let saturation: Float
    let temperature: Float
    let tint: Float
    let contrast: Float
    let brightness: Float
    let bloom: Float
    let vignette: Float
    let grain: Float
}

struct FilterEffects {
    let fisheye: Float
    let mono: Float
    let colorShift: Float
    let vignette: Float
    let lightLeak: Float
    let sepia: Float
    let blur: Float
    let mirror: Float
}

enum FilterCatalog {
    static let all: [FilterPreset] = [
        preset("retro-flash", "直闪", ["#f6d089", "#202327"], [1.32, 0.12, -0.04, 0.48, -0.03, 0.06, 0.22, 0], [0, 0, 0, 0.22, 0.04, 0.10, 0, 0]),
        preset("kodak-gold", "柯达金", ["#f4be58", "#d66f32"], [1.34, 0.24, -0.05, 0.34, 0.04, 0.10, 0.12, 0], [0, 0, 0, 0.12, 0.03, 0.12, 0, 0]),
        preset("portra-cream", "奶油人像", ["#ffe2c7", "#f7b5a2"], [1.16, 0.18, 0.08, 0.12, 0.10, 0.14, 0.08, 0], [0, 0, 0, 0.08, 0, 0.04, 0.02, 0]),
        preset("fuji-green", "富士绿", ["#546f4b", "#d9d1a2"], [1.20, -0.04, -0.24, 0.30, 0.04, 0.08, 0.18, 0], [0, 0, 0, 0.14, 0, 0.10, 0, 0]),
        preset("teal-orange", "青橙电影", ["#1e6a72", "#f1a14b"], [1.26, 0.08, -0.16, 0.48, -0.02, 0.08, 0.24, 0], [0, 0, 0, 0.24, 0, 0.06, 0, 0]),
        preset("moody-dark", "暗调", ["#14171b", "#6c5a47"], [1.08, -0.08, 0.04, 0.56, -0.08, 0.04, 0.34, 0], [0, 0, 0, 0.34, 0, 0.04, 0, 0]),
        preset("k-clean", "韩系清透", ["#dff8ff", "#f9e8d6"], [1.12, -0.08, 0.06, 0.08, 0.12, 0.10, 0.04, 0], [0, 0, 0, 0.04, 0, 0, 0.02, 0]),
        preset("y2k-digicam", "Y2K", ["#65d6ff", "#ff6aa2"], [1.46, -0.14, 0.20, 0.46, 0.02, 0.12, 0.14, 0], [0, 0, 0.008, 0.12, 0.03, 0, 0, 0]),
        preset("ilford-noir", "银盐黑白", ["#1f1f1f", "#f1f1ea"], [1.00, 0, 0, 0.62, -0.04, 0.03, 0.34, 0], [0, 1, 0, 0.34, 0, 0.02, 0, 0]),
        preset("blue-hour", "蓝调夜景", ["#536fd6", "#111a30"], [1.12, -0.36, 0.30, 0.42, -0.06, 0.14, 0.28, 0], [0, 0, 0.004, 0.26, 0, 0, 0, 0])
    ]

    private static func preset(
        _ id: String,
        _ title: String,
        _ gradientHex: [String],
        _ color: [Float],
        _ effects: [Float]
    ) -> FilterPreset {
        FilterPreset(
            id: id,
            title: title,
            gradient: gradientHex.map { UIColor(hex: $0) },
            color: FilterColor(
                saturation: color[0],
                temperature: color[1],
                tint: color[2],
                contrast: color[3],
                brightness: color[4],
                bloom: color[5],
                vignette: color[6],
                grain: color[7]
            ),
            effects: FilterEffects(
                fisheye: effects[0],
                mono: effects[1],
                colorShift: effects[2],
                vignette: effects[3],
                lightLeak: effects[4],
                sepia: effects[5],
                blur: effects[6],
                mirror: effects[7]
            )
        )
    }
}

private extension UIColor {
    convenience init(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let scanner = Scanner(string: value)
        var rgb: UInt64 = 0
        scanner.scanHexInt64(&rgb)

        let red = CGFloat((rgb >> 16) & 0xff) / 255
        let green = CGFloat((rgb >> 8) & 0xff) / 255
        let blue = CGFloat(rgb & 0xff) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}
