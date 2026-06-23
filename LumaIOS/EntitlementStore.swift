import Foundation

final class EntitlementStore {
    static let shared = EntitlementStore()

    private let defaults = UserDefaults.standard
    private let trialPrefix = "com.luma.pro-filter-trial-used."

    private init() {}

    var isProUser: Bool {
        NativeAppConfig.pro.debugUnlockAllFilters
    }

    func canUse(_ preset: FilterPreset) -> Bool {
        isProUser || isFreeFilter(preset) || canTry(preset)
    }

    func isFreeFilter(_ preset: FilterPreset) -> Bool {
        freeFilterIDs.contains(preset.id)
    }

    func canTry(_ preset: FilterPreset) -> Bool {
        !isProUser && !isFreeFilter(preset) && !hasUsedTrial(for: preset)
    }

    func consumeTrialIfNeeded(for preset: FilterPreset) -> Bool {
        guard canTry(preset) else { return false }
        defaults.set(true, forKey: trialKey(for: preset))
        return true
    }

    func hasUsedTrial(for preset: FilterPreset) -> Bool {
        defaults.bool(forKey: trialKey(for: preset))
    }

    private var freeFilterIDs: Set<String> {
        let freeCount = max(0, FilterCatalog.all.count - NativeAppConfig.pro.paidFilterCount)
        return Set(FilterCatalog.all.prefix(freeCount).map(\.id))
    }

    private func trialKey(for preset: FilterPreset) -> String {
        trialPrefix + preset.id
    }
}
