import Foundation

final class EntitlementStore {
    static let shared = EntitlementStore()

    private init() {}

    var isProUser: Bool {
        NativeAppConfig.pro.debugUnlockAllFilters
    }

    func canUse(_ preset: FilterPreset) -> Bool {
        isProUser || freeFilterIDs.contains(preset.id)
    }

    private var freeFilterIDs: Set<String> {
        Set(FilterCatalog.all.prefix(NativeAppConfig.pro.freeFilterCount).map(\.id))
    }
}
