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
        let amount = Double(FilterIntensityMapping.effectiveIntensity(for: intensity))
        let extent = image.extent
        guard amount > 0.001 else { return image.cropped(to: extent) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let cubeData = LUTFilterEngine.shared.cubeData(for: id, grade: grade, intensity: amount) else {
            return image.cropped(to: extent)
        }

        let output = image
            .clampedToExtent()
            .applyingFilter("CIColorCubeWithColorSpace", parameters: [
                "inputCubeDimension": NSNumber(value: LUTFilterEngine.cubeDimension),
                "inputCubeData": cubeData as NSData,
                "inputColorSpace": colorSpace
            ])
            .cropped(to: extent)

        return output
    }

    func prepareForCapture() {
        let fullIntensity = Double(FilterIntensityMapping.effectiveIntensity(for: 1))
        _ = LUTFilterEngine.shared.cubeData(for: id, grade: grade, intensity: fullIntensity)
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
    case flashDiaryFrame
    case glassPlate
    case urbanScan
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
        let punch = min(1.35, intensity * 1.28)
        let colorPunch = min(1.5, intensity * 1.38)

        output = mix(output, applyExposure(output, grade.exposure * 1.18), punch)
        output = mix(output, applyContrast(output, 1 + grade.contrast * 1.22), punch)
        output = mix(output, applyTemperature(output, temperature: grade.temperature * 1.42, tint: grade.tint * 1.42), colorPunch)
        output = mix(output, applySaturation(output, 1 + grade.saturation * 1.34), colorPunch)
        output = mix(output, applyFade(output, fade: grade.fade * 1.18, lift: grade.blackLift * 1.24), punch)
        output = mix(output, applyHighlightRollOff(output, softness: grade.highlightSoftness * 1.22), punch)

        let biased = SIMD3(
            output.x + grade.redBias * 1.5,
            output.y + grade.greenBias * 1.5,
            output.z + grade.blueBias * 1.5
        )
        output = mix(output, biased, colorPunch)

        if grade.gamma != 1 {
            output = mix(output, SIMD3(
                pow(max(0, output.x), grade.gamma),
                pow(max(0, output.y), grade.gamma),
                pow(max(0, output.z), grade.gamma)
            ), punch)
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
        preset("sunfade-200", "Sunfade 200", ["#f3deb8", "#6c7f82"], .instantPrint, grade(exposure: 0.12, contrast: 0.12, saturation: 0.03, temperature: 0.16, tint: -0.04, fade: 0.06, blackLift: 0.025, highlightSoftness: 0.06, redBias: 0.018, greenBias: 0.008, blueBias: -0.024, gamma: 0.95), finish(grain: 0, vignette: 0.035, sharpness: 1.16)),
        preset("proof-frame", "Proof Frame", ["#0f0f0f", "#f36d31"], .contactSheet, grade(exposure: 0.04, contrast: 0.32, saturation: 0.08, temperature: 0.03, tint: -0.02, fade: 0.03, blackLift: 0.015, highlightSoftness: 0.04, redBias: 0.010, greenBias: 0.002, blueBias: -0.006, gamma: 0.99), finish(grain: 0, vignette: 0.07, sharpness: 1.12)),
        preset("aqua-chrome", "Aqua Chrome", ["#4ecbff", "#f05a2a"], .standard, grade(exposure: 0.06, contrast: 0.42, saturation: 0.28, temperature: -0.10, tint: -0.04, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.03, redBias: 0.020, greenBias: 0.010, blueBias: 0.045, gamma: 0.93), finish(grain: 0, vignette: 0.03, sharpness: 1.24)),
        preset("flash-diary", "Flash Diary", ["#f9e4b0", "#101214"], .flashDiaryFrame, grade(exposure: 0.09, contrast: 0.38, saturation: 0.12, temperature: 0.05, tint: 0.03, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.02, redBias: 0.016, greenBias: 0.004, blueBias: -0.002, gamma: 0.96), finish(grain: 0, vignette: 0.05, sharpness: 1.18)),
        preset("urban-negative", "Urban Negative", ["#d9d1c7", "#233234"], .urbanScan, grade(exposure: -0.01, contrast: 0.34, saturation: -0.06, temperature: -0.08, tint: -0.10, fade: 0.01, blackLift: 0.005, highlightSoftness: 0.04, redBias: 0.010, greenBias: 0.012, blueBias: -0.006, gamma: 1.01), finish(grain: 0, vignette: 0.06, sharpness: 1.18)),
        preset("golden-date", "Golden Date", ["#f0c171", "#29333a"], .dateStamp, grade(exposure: 0.04, contrast: 0.34, saturation: 0.16, temperature: 0.12, tint: -0.02, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.04, redBias: 0.018, greenBias: 0.002, blueBias: -0.018, gamma: 0.97), finish(grain: 0, vignette: 0.07, sharpness: 1.15)),
        preset("slide-mount", "Slide Mount", ["#e8dec8", "#1b2528"], .slideMount, grade(exposure: 0.00, contrast: 0.42, saturation: 0.24, temperature: -0.06, tint: -0.10, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.03, redBias: 0.010, greenBias: 0.004, blueBias: -0.016, gamma: 1.00), finish(grain: 0, vignette: 0.08, sharpness: 1.16)),
        preset("cinema-strip", "Cinema Strip", ["#101010", "#d9a35f"], .cinemaStrip, grade(exposure: -0.01, contrast: 0.38, saturation: 0.14, temperature: 0.10, tint: 0.03, fade: 0.01, blackLift: 0.005, highlightSoftness: 0.04, redBias: 0.016, greenBias: 0.001, blueBias: -0.012, gamma: 0.98), finish(grain: 0, vignette: 0.09, sharpness: 1.12)),
        preset("glossy-clear", "Glossy Clear", ["#f7faff", "#52d7ff"], .glassPlate, grade(exposure: 0.08, contrast: 0.48, saturation: 0.36, temperature: -0.11, tint: -0.05, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.02, redBias: 0.018, greenBias: 0.018, blueBias: 0.048, gamma: 0.89), finish(grain: 0, vignette: 0.015, sharpness: 1.34)),
        preset("amber-gate", "Amber Gate", ["#ff8e35", "#080808"], .blackFilmFrame, grade(exposure: 0.02, contrast: 0.36, saturation: 0.10, temperature: 0.13, tint: -0.04, fade: 0.02, blackLift: 0.01, highlightSoftness: 0.04, redBias: 0.018, greenBias: 0.004, blueBias: -0.020, gamma: 0.98), finish(grain: 0, vignette: 0.08, sharpness: 1.14)),
        preset("blue-motel", "Blue Motel", ["#4ac7ff", "#071733"], .dateStamp, grade(exposure: -0.03, contrast: 0.40, saturation: 0.18, temperature: -0.26, tint: 0.10, fade: 0.01, blackLift: 0.005, highlightSoftness: 0.03, redBias: -0.012, greenBias: 0.002, blueBias: 0.046, gamma: 1.00), finish(grain: 0, vignette: 0.09, sharpness: 1.18)),
        preset("silver-mist", "Silver Mist", ["#d7dee0", "#74858a"], .slideMount, grade(exposure: 0.04, contrast: 0.12, saturation: -0.36, temperature: -0.08, tint: -0.02, fade: 0.06, blackLift: 0.025, highlightSoftness: 0.06, redBias: -0.008, greenBias: 0.006, blueBias: 0.014, gamma: 1.01), finish(grain: 0, vignette: 0.05, sharpness: 1.12)),
        preset("mono-press", "Mono Press", ["#f4f4f0", "#070707"], .blackFilmFrame, grade(exposure: 0.03, contrast: 0.60, saturation: -1.0, temperature: 0.00, tint: 0.00, fade: 0.00, blackLift: 0.00, highlightSoftness: 0.02, redBias: 0.000, greenBias: 0.000, blueBias: 0.000, gamma: 0.98), finish(grain: 0, vignette: 0.09, sharpness: 1.22)),
        preset("seafoam-ccd", "Seafoam CCD", ["#77d0bf", "#183b3d"], .dateStamp, grade(exposure: 0.02, contrast: 0.30, saturation: 0.12, temperature: -0.14, tint: -0.18, fade: 0.01, blackLift: 0.005, highlightSoftness: 0.03, redBias: -0.024, greenBias: 0.032, blueBias: 0.020, gamma: 0.99), finish(grain: 0, vignette: 0.07, sharpness: 1.18))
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
