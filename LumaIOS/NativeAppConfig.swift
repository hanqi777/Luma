import Foundation

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let trialLimit: Int
}

enum NativeAppConfig {
    static let pro = ProConfig(
        debugUnlockAllFilters: false,
        trialLimit: 10
    )
}
