import Foundation

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let trialLimit: Int
    let lifetimeProductID: String
}

enum NativeAppConfig {
    static let pro = ProConfig(
        debugUnlockAllFilters: false,
        trialLimit: 10,
        lifetimeProductID: "com.kyriehan.luma.pro.lifetime"
    )
}
