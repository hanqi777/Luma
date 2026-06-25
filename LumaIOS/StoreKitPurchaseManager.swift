import Foundation
import StoreKit

@MainActor
final class StoreKitPurchaseManager {
    enum PurchaseError: LocalizedError {
        case productUnavailable
        case pending
        case verificationFailed

        var errorDescription: String? {
            switch self {
            case .productUnavailable:
                "The Pro purchase is not available yet."
            case .pending:
                "The purchase is pending approval."
            case .verificationFailed:
                "The App Store could not verify this purchase."
            }
        }
    }

    static let shared = StoreKitPurchaseManager()

    private let entitlementStore = EntitlementStore.shared
    private var product: Product?
    private var transactionUpdatesTask: Task<Void, Never>?

    private init() {}

    deinit {
        transactionUpdatesTask?.cancel()
    }

    var cachedProduct: Product? {
        product
    }

    func start() {
        guard transactionUpdatesTask == nil else { return }

        transactionUpdatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { continue }
                if let transaction = try? verifiedTransaction(from: result) {
                    await apply(transaction)
                    await transaction.finish()
                }
            }
        }
    }

    func loadProduct(forceReload: Bool = false) async throws -> Product {
        if let product, !forceReload {
            return product
        }

        let products = try await Product.products(for: [entitlementStore.lifetimeProductID])
        guard let loadedProduct = products.first(where: { $0.id == entitlementStore.lifetimeProductID }) else {
            throw PurchaseError.productUnavailable
        }

        product = loadedProduct
        return loadedProduct
    }

    func refreshEntitlements() async {
        var hasLifetimeUnlock = false

        for await result in Transaction.currentEntitlements {
            guard let transaction = try? verifiedTransaction(from: result) else { continue }
            if isLifetimeUnlock(transaction) {
                hasLifetimeUnlock = true
            }
        }

        entitlementStore.updateProPurchased(hasLifetimeUnlock)
    }

    func purchaseLifetimePro() async throws -> Bool {
        let product = try await loadProduct()
        let result = try await product.purchase()

        switch result {
        case .success(let verification):
            let transaction = try verifiedTransaction(from: verification)
            guard isLifetimeUnlock(transaction) else {
                throw PurchaseError.verificationFailed
            }

            entitlementStore.updateProPurchased(true)
            await transaction.finish()
            return true
        case .userCancelled:
            return false
        case .pending:
            throw PurchaseError.pending
        @unknown default:
            throw PurchaseError.verificationFailed
        }
    }

    func restorePurchases() async throws -> Bool {
        try await AppStore.sync()
        await refreshEntitlements()
        return entitlementStore.isProUser
    }

    private func verifiedTransaction(
        from result: VerificationResult<Transaction>
    ) throws -> Transaction {
        switch result {
        case .verified(let transaction):
            return transaction
        case .unverified:
            throw PurchaseError.verificationFailed
        }
    }

    private func isLifetimeUnlock(_ transaction: Transaction) -> Bool {
        transaction.revocationDate == nil
            && transaction.productType == .nonConsumable
            && transaction.productID == entitlementStore.lifetimeProductID
            && ProPurchasePolicy.isLifetimeProductID(transaction.productID)
    }

    private func apply(_ transaction: Transaction) async {
        guard isLifetimeUnlock(transaction) else { return }
        entitlementStore.updateProPurchased(true)
    }
}
