import Foundation

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let paidFilterCount: Int
}

enum NativeAppConfig {
    static let pro = ProConfig(
        debugUnlockAllFilters: true,
        paidFilterCount: 10
    )
}
