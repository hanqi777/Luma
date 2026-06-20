import Foundation

struct BeautyConfig {
    let smoothing: Float
    let whitening: Float
    let faceSlimming: Float
    let sharpness: Float
}

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let freeFilterCount: Int
}

enum NativeAppConfig {
    static let beauty = BeautyConfig(
        smoothing: 0.28,
        whitening: 0.24,
        faceSlimming: 0.20,
        sharpness: 0.58
    )

    static let pro = ProConfig(
        debugUnlockAllFilters: true,
        freeFilterCount: 10
    )
}
