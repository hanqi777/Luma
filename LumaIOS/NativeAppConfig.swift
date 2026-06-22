import Foundation

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let freeFilterCount: Int
}

enum NativeAppConfig {
    static let pro = ProConfig(
        debugUnlockAllFilters: false,
        freeFilterCount: 10
    )
}
