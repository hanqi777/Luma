import Foundation
import Security

protocol TrialUsageStore {
    func loadTrialUsage() -> [String: Int]
    func saveTrialUsage(_ usage: [String: Int])
}

final class KeychainTrialUsageStore: TrialUsageStore {
    private let service = "com.luma.entitlements"
    private let account = "trial-usage"

    func loadTrialUsage() -> [String: Int] {
        var query: [String: Any] = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return [:]
        }

        return (try? JSONDecoder().decode([String: Int].self, from: data)) ?? [:]
    }

    func saveTrialUsage(_ usage: [String: Int]) {
        guard let data = try? JSONEncoder().encode(usage) else { return }

        let query = baseQuery()
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

final class InMemoryTrialUsageStore: TrialUsageStore {
    private var usage: [String: Int]

    init(initialUsage: [String: Int] = [:]) {
        self.usage = initialUsage
    }

    func loadTrialUsage() -> [String: Int] {
        usage
    }

    func saveTrialUsage(_ usage: [String: Int]) {
        self.usage = usage
    }
}

final class EntitlementStore {
    static let shared = EntitlementStore()

    private let defaults: UserDefaults
    private let proPurchasedKey = "com.luma.pro-purchased"
    private let legacyTrialUsedCountPrefix = "com.luma.pro-filter-trial-used-count."
    private let extraFreeFilterIDs: Set<String> = [
        "proof-frame",
        "flash-diary",
        "urban-negative",
        "glossy-clear"
    ]
    private let trialUsageStore: TrialUsageStore
    private var trialUsage: [String: Int]
    private let lock = NSLock()

    init(
        defaults: UserDefaults = .standard,
        trialUsageStore: TrialUsageStore = KeychainTrialUsageStore()
    ) {
        self.defaults = defaults
        self.trialUsageStore = trialUsageStore
        let persisted = trialUsageStore.loadTrialUsage()
        let migrated = Self.migrateLegacyTrialUsage(from: defaults, prefix: legacyTrialUsedCountPrefix)
        if persisted.isEmpty, !migrated.isEmpty {
            self.trialUsage = migrated
            trialUsageStore.saveTrialUsage(migrated)
            Self.clearLegacyTrialUsage(from: defaults, prefix: legacyTrialUsedCountPrefix, keys: migrated.keys)
        } else {
            self.trialUsage = persisted.merging(migrated) { current, new in max(current, new) }
            if !migrated.isEmpty {
                trialUsageStore.saveTrialUsage(self.trialUsage)
                Self.clearLegacyTrialUsage(from: defaults, prefix: legacyTrialUsedCountPrefix, keys: migrated.keys)
            }
        }
    }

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
        usedTrialCount(for: preset.id)
    }

    func remainingTrialCount(for preset: FilterPreset) -> Int {
        remainingTrialCount(for: preset.id)
    }

    func canUse(_ preset: FilterPreset) -> Bool {
        isProUser || isFreeFilter(preset) || canTry(filterID: preset.id)
    }

    func isFreeFilter(_ preset: FilterPreset) -> Bool {
        preset.outputStyle == .standard || extraFreeFilterIDs.contains(preset.id)
    }

    func canTry(_ preset: FilterPreset) -> Bool {
        canTry(filterID: preset.id)
    }

    func consumeTrialIfNeeded(for preset: FilterPreset) -> Bool {
        consumeTrialIfNeeded(for: preset.id, isFreeFilter: isFreeFilter(preset))
    }

    func markProPurchased() {
        defaults.set(true, forKey: proPurchasedKey)
    }

    func updateProPurchased(_ purchased: Bool) {
        defaults.set(purchased, forKey: proPurchasedKey)
    }

    func usedTrialCount(for filterID: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return min(trialLimit, max(0, trialUsage[filterID] ?? 0))
    }

    func remainingTrialCount(for filterID: String) -> Int {
        max(0, trialLimit - usedTrialCount(for: filterID))
    }

    func canTry(filterID: String) -> Bool {
        canTry(filterID: filterID, isFreeFilter: extraFreeFilterIDs.contains(filterID))
    }

    func consumeTrialIfNeeded(for filterID: String) -> Bool {
        consumeTrialIfNeeded(for: filterID, isFreeFilter: extraFreeFilterIDs.contains(filterID))
    }

    private func canTry(filterID: String, isFreeFilter: Bool) -> Bool {
        !isProUser && !isFreeFilter && remainingTrialCount(for: filterID) > 0
    }

    private func consumeTrialIfNeeded(for filterID: String, isFreeFilter: Bool) -> Bool {
        guard canTry(filterID: filterID, isFreeFilter: isFreeFilter) else { return false }

        lock.lock()
        let nextValue = min(trialLimit, (trialUsage[filterID] ?? 0) + 1)
        trialUsage[filterID] = nextValue
        let snapshot = trialUsage
        lock.unlock()

        trialUsageStore.saveTrialUsage(snapshot)
        return true
    }

    private static func migrateLegacyTrialUsage(from defaults: UserDefaults, prefix: String) -> [String: Int] {
        let values = defaults.dictionaryRepresentation()
        var migrated: [String: Int] = [:]
        for (key, value) in values where key.hasPrefix(prefix) {
            let filterID = String(key.dropFirst(prefix.count))
            if let number = value as? Int {
                migrated[filterID] = number
            } else if let number = value as? NSNumber {
                migrated[filterID] = number.intValue
            }
        }
        return migrated
    }

    private static func clearLegacyTrialUsage(from defaults: UserDefaults, prefix: String, keys: Dictionary<String, Int>.Keys) {
        for key in keys {
            defaults.removeObject(forKey: prefix + key)
        }
    }
}
