import CoreImage
import UIKit

struct FilterPreset: Equatable {
    let id: String
    let title: String
    let gradient: [UIColor]
    let outputStyle: FilterOutputStyle
    private let grade: LUTGrade
    private let finish: FilmFinish

    fileprivate init(
        id: String,
        title: String,
        gradient: [UIColor],
        outputStyle: FilterOutputStyle,
        grade: LUTGrade,
        finish: FilmFinish
    ) {
        self.id = id
        self.title = title
        self.gradient = gradient
        self.outputStyle = outputStyle
        self.grade = grade
        self.finish = finish
    }

    static func == (lhs: FilterPreset, rhs: FilterPreset) -> Bool {
        lhs.id == rhs.id
    }

    func apply(to image: CIImage, intensity: Float) -> CIImage {
        let linearAmount = Double(max(0, min(1, intensity)))
        let amount = pow(linearAmount, 0.82)
        let extent = image.extent
        guard amount > 0.001 else { return image.cropped(to: extent) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let cubeData = LUTFilterEngine.shared.cubeData(for: id, grade: grade, intensity: amount) else {
            return image.cropped(to: extent)
        }

        var output = image
            .clampedToExtent()
            .applyingFilter("CIColorCubeWithColorSpace", parameters: [
                "inputCubeDimension": NSNumber(value: LUTFilterEngine.cubeDimension),
                "inputCubeData": cubeData as NSData,
                "inputColorSpace": colorSpace
            ])
            .cropped(to: extent)

        if finish.vignette > 0 {
            output = output.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: CGFloat(finish.vignette * amount),
                kCIInputRadiusKey: 1.10
            ])
        }

        return output
            .applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: 0.34 + amount * finish.sharpness * 1.22
            ])
            .cropped(to: extent)
    }
}

enum FilterOutputStyle {
    case standard
    case instantPrint
    case blackFilmFrame
    case slideMount
    case cinemaStrip
    case contactSheet
    case dateStamp
}

private struct LUTGrade: Hashable {
    let exposure: Double
    let contrast: Double
    let saturation: Double
    let temperature: Double
    let tint: Double
    let fade: Double
    let blackLift: Double
    let highlightSoftness: Double
    let redBias: Double
    let greenBias: Double
    let blueBias: Double
    let gamma: Double
}

private struct FilmFinish: Hashable {
    let grain: Double
    let vignette: Double
    let sharpness: Double
}

private final class LUTFilterEngine {
    static let shared = LUTFilterEngine()
    static let cubeDimension = 32

    private var cache: [String: Data] = [:]
    private let lock = NSLock()

    func cubeData(for id: String, grade: LUTGrade, intensity: Double) -> Data? {
        let quantizedIntensity = Int((intensity * 100).rounded())
        let key = "\(id)-\(quantizedIntensity)"

        lock.lock()
        if let data = cache[key] {
            lock.unlock()
            return data
        }
        lock.unlock()

        let data = makeCubeData(grade: grade, intensity: Double(quantizedIntensity) / 100)

        lock.lock()
        cache[key] = data
        lock.unlock()

        return data
    }

    private func makeCubeData(grade: LUTGrade, intensity: Double) -> Data {
        let dimension = Self.cubeDimension
        let floatCount = dimension * dimension * dimension * 4
        var values = [Float](repeating: 0, count: floatCount)
        var offset = 0

        for blueIndex in 0..<dimension {
            let blue = Double(blueIndex) / Double(dimension - 1)
            for greenIndex in 0..<dimension {
                let green = Double(greenIndex) / Double(dimension - 1)
                for redIndex in 0..<dimension {
                    let red = Double(redIndex) / Double(dimension - 1)
                    let graded = apply(grade: grade, to: SIMD3(red, green, blue), intensity: intensity)
                    values[offset] = Float(graded.x)
                    values[offset + 1] = Float(graded.y)
                    values[offset + 2] = Float(graded.z)
                    values[offset + 3] = 1
                    offset += 4
                }
            }
        }

        return values.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
    }

    private func apply(grade: LUTGrade, to color: SIMD3<Double>, intensity: Double) -> SIMD3<Double> {
        var output = color

        output = mix(output, applyExposure(output, grade.exposure), intensity)
        output = mix(output, applyContrast(output, 1 + grade.contrast), intensity)
        output = mix(output, applyTemperature(output, temperature: grade.temperature, tint: grade.tint), intensity)
        output = mix(output, applySaturation(output, 1 + grade.saturation), intensity)
        output = mix(output, applyFade(output, fade: grade.fade, lift: grade.blackLift), intensity)
        output = mix(output, applyHighlightRollOff(output, softness: grade.highlightSoftness), intensity)

        let biased = SIMD3(
            output.x + grade.redBias,
            output.y + grade.greenBias,
            output.z + grade.blueBias
        )
        output = mix(output, biased, intensity)

        if grade.gamma != 1 {
            output = mix(output, SIMD3(
                pow(max(0, output.x), grade.gamma),
                pow(max(0, output.y), grade.gamma),
                pow(max(0, output.z), grade.gamma)
            ), intensity)
        }

        return clamp(output)
    }

    private func applyExposure(_ color: SIMD3<Double>, _ exposure: Double) -> SIMD3<Double> {
        let multiplier = pow(2, exposure)
        return color * multiplier
    }

    private func applyContrast(_ color: SIMD3<Double>, _ contrast: Double) -> SIMD3<Double> {
        (color - SIMD3(repeating: 0.5)) * contrast + SIMD3(repeating: 0.5)
    }

    private func applySaturation(_ color: SIMD3<Double>, _ saturation: Double) -> SIMD3<Double> {
        let luma = color.x * 0.2126 + color.y * 0.7152 + color.z * 0.0722
        return SIMD3(repeating: luma) + (color - SIMD3(repeating: luma)) * saturation
    }

    private func applyTemperature(_ color: SIMD3<Double>, temperature: Double, tint: Double) -> SIMD3<Double> {
        SIMD3(
            color.x + temperature * 0.11 + tint * 0.035,
            color.y - abs(tint) * 0.045,
            color.z - temperature * 0.12 + tint * 0.045
        )
    }

    private func applyFade(_ color: SIMD3<Double>, fade: Double, lift: Double) -> SIMD3<Double> {
        let faded = color * (1 - fade * 0.18) + SIMD3(repeating: fade * 0.075)
        let shadowWeight = SIMD3(
            pow(max(0, 1 - color.x), 2),
            pow(max(0, 1 - color.y), 2),
            pow(max(0, 1 - color.z), 2)
        )
        return faded + shadowWeight * lift * 0.12
    }

    private func applyHighlightRollOff(_ color: SIMD3<Double>, softness: Double) -> SIMD3<Double> {
        guard softness > 0 else { return color }
        let rolled = SIMD3(
            1 - exp(-color.x * (1 + softness * 0.75)),
            1 - exp(-color.y * (1 + softness * 0.75)),
            1 - exp(-color.z * (1 + softness * 0.75))
        )
        return mix(color, rolled, min(0.55, softness))
    }

    private func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> {
        a + (b - a) * t
    }

    private func clamp(_ color: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(
            min(1, max(0, color.x)),
            min(1, max(0, color.y)),
            min(1, max(0, color.z))
        )
    }
}

enum FilterCatalog {
    static let all: [FilterPreset] = [
        preset("late-noon", "Late Noon", ["#f1dcae", "#a99a78"], .instantPrint, grade(exposure: 0.10, contrast: -0.02, saturation: -0.08, temperature: 0.20, tint: -0.03, fade: 0.18, blackLift: 0.08, highlightSoftness: 0.28, redBias: 0.020, greenBias: 0.006, blueBias: -0.032, gamma: 0.96), finish(grain: 0, vignette: 0.07, sharpness: 0.64)),
        preset("glossy-clear", "Glossy Clear", ["#ffd9df", "#dff8ff"], .standard, grade(exposure: 0.11, contrast: 0.16, saturation: 0.10, temperature: 0.04, tint: 0.10, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.10, redBias: 0.018, greenBias: 0.004, blueBias: 0.010, gamma: 0.94), finish(grain: 0, vignette: 0.02, sharpness: 0.90)),
        preset("amber-gate", "Amber Gate", ["#ff8e35", "#080808"], .blackFilmFrame, grade(exposure: 0.02, contrast: 0.31, saturation: 0.08, temperature: 0.13, tint: -0.04, fade: 0.04, blackLift: 0.02, highlightSoftness: 0.08, redBias: 0.018, greenBias: 0.004, blueBias: -0.020, gamma: 0.98), finish(grain: 0, vignette: 0.15, sharpness: 0.68)),
        preset("slide-mount", "Slide Mount", ["#e8dec8", "#1b2528"], .slideMount, grade(exposure: 0.00, contrast: 0.38, saturation: 0.22, temperature: -0.06, tint: -0.10, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.05, redBias: 0.010, greenBias: 0.004, blueBias: -0.016, gamma: 1.01), finish(grain: 0, vignette: 0.16, sharpness: 0.70)),
        preset("cinema-strip", "Cinema Strip", ["#101010", "#d9a35f"], .cinemaStrip, grade(exposure: -0.01, contrast: 0.33, saturation: 0.12, temperature: 0.10, tint: 0.03, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.07, redBias: 0.016, greenBias: 0.001, blueBias: -0.012, gamma: 0.99), finish(grain: 0, vignette: 0.18, sharpness: 0.66)),
        preset("proof-frame", "Proof Frame", ["#0f0f0f", "#f36d31"], .contactSheet, grade(exposure: 0.04, contrast: 0.26, saturation: 0.06, temperature: 0.03, tint: -0.02, fade: 0.06, blackLift: 0.03, highlightSoftness: 0.08, redBias: 0.010, greenBias: 0.002, blueBias: -0.006, gamma: 0.99), finish(grain: 0, vignette: 0.12, sharpness: 0.64)),
        preset("golden-date", "Golden Date", ["#f0c171", "#29333a"], .dateStamp, grade(exposure: 0.04, contrast: 0.28, saturation: 0.14, temperature: 0.12, tint: -0.02, fade: 0.04, blackLift: 0.02, highlightSoftness: 0.08, redBias: 0.018, greenBias: 0.002, blueBias: -0.018, gamma: 0.98), finish(grain: 0, vignette: 0.11, sharpness: 0.70)),
        preset("flash-diary", "Flash Diary", ["#f9e4b0", "#101214"], .standard, grade(exposure: 0.09, contrast: 0.34, saturation: 0.10, temperature: 0.05, tint: 0.03, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.03, redBias: 0.016, greenBias: 0.004, blueBias: -0.002, gamma: 0.96), finish(grain: 0, vignette: 0.09, sharpness: 0.78)),
        preset("chrome-slide", "Chrome Slide", ["#184f5d", "#f0a34a"], .standard, grade(exposure: -0.01, contrast: 0.36, saturation: 0.24, temperature: -0.08, tint: -0.12, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.05, redBias: 0.012, greenBias: 0.002, blueBias: -0.018, gamma: 1.01), finish(grain: 0, vignette: 0.18, sharpness: 0.68)),
        preset("mono-grain", "Mono Clear", ["#111111", "#eae7df"], .standard, grade(exposure: 0.00, contrast: 0.48, saturation: -1.0, temperature: 0.00, tint: 0.00, fade: 0.03, blackLift: 0.02, highlightSoftness: 0.04, redBias: 0.000, greenBias: 0.000, blueBias: 0.000, gamma: 1.00), finish(grain: 0, vignette: 0.22, sharpness: 0.74)),
        preset("prism-date", "Prism Date", ["#3345a8", "#ff7a3d"], .dateStamp, grade(exposure: 0.00, contrast: 0.34, saturation: 0.18, temperature: -0.10, tint: 0.14, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.05, redBias: 0.010, greenBias: -0.006, blueBias: 0.022, gamma: 0.99), finish(grain: 0, vignette: 0.16, sharpness: 0.76)),
        preset("sunfade-200", "Sunfade 200", ["#f3deb8", "#6c7f82"], .instantPrint, grade(exposure: 0.12, contrast: -0.10, saturation: -0.04, temperature: 0.18, tint: -0.05, fade: 0.22, blackLift: 0.09, highlightSoftness: 0.30, redBias: 0.018, greenBias: 0.008, blueBias: -0.024, gamma: 0.96), finish(grain: 0, vignette: 0.06, sharpness: 0.62)),
        preset("metro-flash", "Metro Flash", ["#d6e2f3", "#050607"], .cinemaStrip, grade(exposure: 0.07, contrast: 0.42, saturation: -0.18, temperature: -0.12, tint: 0.02, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.06, redBias: -0.006, greenBias: 0.000, blueBias: 0.024, gamma: 0.96), finish(grain: 0, vignette: 0.20, sharpness: 0.82)),
        preset("dusty-rose", "Dusty Rose", ["#f2dadf", "#8c6572"], .instantPrint, grade(exposure: 0.10, contrast: -0.04, saturation: -0.10, temperature: 0.03, tint: 0.20, fade: 0.16, blackLift: 0.07, highlightSoftness: 0.18, redBias: 0.026, greenBias: -0.010, blueBias: 0.012, gamma: 0.98), finish(grain: 0, vignette: 0.08, sharpness: 0.64)),
        preset("blue-motel", "Blue Motel", ["#4ac7ff", "#071733"], .dateStamp, grade(exposure: -0.03, contrast: 0.34, saturation: 0.16, temperature: -0.26, tint: 0.10, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.06, redBias: -0.012, greenBias: 0.002, blueBias: 0.046, gamma: 1.01), finish(grain: 0, vignette: 0.24, sharpness: 0.78)),
        preset("amber-date", "Amber Date", ["#f0c06e", "#7b5130"], .dateStamp, grade(exposure: 0.07, contrast: 0.22, saturation: 0.04, temperature: 0.25, tint: -0.04, fade: 0.10, blackLift: 0.05, highlightSoftness: 0.16, redBias: 0.028, greenBias: 0.006, blueBias: -0.040, gamma: 0.97), finish(grain: 0, vignette: 0.12, sharpness: 0.68)),
        preset("silver-mist", "Silver Mist", ["#d7dee0", "#74858a"], .slideMount, grade(exposure: 0.04, contrast: -0.06, saturation: -0.42, temperature: -0.08, tint: -0.02, fade: 0.18, blackLift: 0.08, highlightSoftness: 0.26, redBias: -0.008, greenBias: 0.006, blueBias: 0.014, gamma: 1.02), finish(grain: 0, vignette: 0.08, sharpness: 0.66)),
        preset("cherry-pop", "Cherry Pop", ["#f0a4b5", "#5f2634"], .instantPrint, grade(exposure: 0.08, contrast: 0.20, saturation: 0.18, temperature: 0.04, tint: 0.22, fade: 0.04, blackLift: 0.02, highlightSoftness: 0.10, redBias: 0.040, greenBias: -0.018, blueBias: 0.004, gamma: 0.97), finish(grain: 0, vignette: 0.12, sharpness: 0.72)),
        preset("mono-press", "Mono Press", ["#f4f4f0", "#070707"], .blackFilmFrame, grade(exposure: 0.03, contrast: 0.56, saturation: -1.0, temperature: 0.00, tint: 0.00, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.04, redBias: 0.000, greenBias: 0.000, blueBias: 0.000, gamma: 0.98), finish(grain: 0, vignette: 0.24, sharpness: 0.84)),
        preset("seafoam-ccd", "Seafoam CCD", ["#77d0bf", "#183b3d"], .dateStamp, grade(exposure: 0.02, contrast: 0.24, saturation: 0.10, temperature: -0.14, tint: -0.18, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.06, redBias: -0.024, greenBias: 0.032, blueBias: 0.020, gamma: 1.00), finish(grain: 0, vignette: 0.14, sharpness: 0.80))
    ]

    private static func preset(
        _ id: String,
        _ title: String,
        _ gradientHex: [String],
        _ outputStyle: FilterOutputStyle,
        _ grade: LUTGrade,
        _ finish: FilmFinish
    ) -> FilterPreset {
        FilterPreset(
            id: id,
            title: title,
            gradient: gradientHex.map { UIColor(hex: $0) },
            outputStyle: outputStyle,
            grade: grade,
            finish: finish
        )
    }

    private static func grade(
        exposure: Double,
        contrast: Double,
        saturation: Double,
        temperature: Double,
        tint: Double,
        fade: Double,
        blackLift: Double,
        highlightSoftness: Double,
        redBias: Double,
        greenBias: Double,
        blueBias: Double,
        gamma: Double
    ) -> LUTGrade {
        LUTGrade(
            exposure: exposure,
            contrast: contrast,
            saturation: saturation,
            temperature: temperature,
            tint: tint,
            fade: fade,
            blackLift: blackLift,
            highlightSoftness: highlightSoftness,
            redBias: redBias,
            greenBias: greenBias,
            blueBias: blueBias,
            gamma: gamma
        )
    }

    private static func finish(grain: Double, vignette: Double, sharpness: Double) -> FilmFinish {
        FilmFinish(grain: grain, vignette: vignette, sharpness: sharpness)
    }
}

private extension UIColor {
    convenience init(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let scanner = Scanner(string: value)
        var rgb: UInt64 = 0
        scanner.scanHexInt64(&rgb)

        let red = Double((rgb >> 16) & 0xff) / 255
        let green = Double((rgb >> 8) & 0xff) / 255
        let blue = Double(rgb & 0xff) / 255
        self.init(red: red, green: green, blue: blue, alpha: 1)
    }
}
