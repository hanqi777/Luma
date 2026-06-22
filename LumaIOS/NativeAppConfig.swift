import Foundation

struct ProConfig {
    let debugUnlockAllFilters: Bool
    let freeFilterCount: Int
}

enum NativeAppConfig {
    static let pro = ProConfig(
        debugUnlockAllFilters: true,
        freeFilterCount: 10
    )
}
