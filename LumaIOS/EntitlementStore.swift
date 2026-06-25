import Foundation

final class EntitlementStore {
    static let shared = EntitlementStore()

    private let defaults = UserDefaults.standard
    private let proPurchasedKey = "com.luma.pro-purchased"
    private let trialUsedCountPrefix = "com.luma.pro-filter-trial-used-count."
    private let extraFreeFilterIDs: Set<String> = [
        "proof-frame",
        "flash-diary",
        "urban-negative",
        "glossy-clear"
    ]

    private init() {}

    var isProUser: Bool {
        NativeAppConfig.pro.debugUnlockAllFilters || defaults.bool(forKey: proPurchasedKey)
    }

    var lifetimeProductID: String {
        NativeAppConfig.pro.lifetimeProductID
    }

    var trialLimit: Int {
        max(0, NativeAppConfig.pro.trialLimit)
    }

    func usedTrialCount(for preset: FilterPreset) -> Int {
        min(trialLimit, max(0, defaults.integer(forKey: trialKey(for: preset))))
    }

    func remainingTrialCount(for preset: FilterPreset) -> Int {
        max(0, trialLimit - usedTrialCount(for: preset))
    }

    func canUse(_ preset: FilterPreset) -> Bool {
        isProUser || isFreeFilter(preset) || canTry(preset)
    }

    func isFreeFilter(_ preset: FilterPreset) -> Bool {
        preset.outputStyle == .standard || extraFreeFilterIDs.contains(preset.id)
    }

    func canTry(_ preset: FilterPreset) -> Bool {
        !isProUser && !isFreeFilter(preset) && remainingTrialCount(for: preset) > 0
    }

    func consumeTrialIfNeeded(for preset: FilterPreset) -> Bool {
        guard canTry(preset) else { return false }
        defaults.set(usedTrialCount(for: preset) + 1, forKey: trialKey(for: preset))
        return true
    }

    func markProPurchased() {
        defaults.set(true, forKey: proPurchasedKey)
    }

    func updateProPurchased(_ purchased: Bool) {
        defaults.set(purchased, forKey: proPurchasedKey)
    }

    private func trialKey(for preset: FilterPreset) -> String {
        trialUsedCountPrefix + preset.id
    }
}
