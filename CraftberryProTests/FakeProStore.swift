import Foundation
@testable import CraftberryPro

/// An in-memory `ProStore` for tests.
actor FakeProStore: ProStore {
    var product: ProProduct? = ProProduct(
        id: "test.pro.monthly",
        displayName: "Craftberry Pro",
        displayPrice: "US$0.99",
        isEligibleForIntroOffer: true
    )
    var purchaseResult: ProPurchaseResult = .purchased
    var purchaseEntitlement: ProEntitlementState = .pro(renewsOn: nil)
    var entitlementState: ProEntitlementState = .free(craftsRemaining: 5)
    var restoreResult: ProRestoreResult = .nothingToRestore
    var restoredEntitlement: ProEntitlementState = .pro(renewsOn: nil)
    private(set) var manageSubscriptionsCount = 0

    private nonisolated let changeStream: AsyncStream<Void>
    private let changeContinuation: AsyncStream<Void>.Continuation

    init() {
        let stream = AsyncStream.makeStream(of: Void.self)
        changeStream = stream.stream
        changeContinuation = stream.continuation
    }

    func loadProduct() async throws -> ProProduct {
        guard let product else {
            throw ProStoreError.productUnavailable(productID: "test.pro.monthly")
        }
        return product
    }

    func purchase() async -> ProPurchaseResult {
        if purchaseResult == .purchased {
            entitlementState = purchaseEntitlement
        }
        return purchaseResult
    }

    func entitlement(freeCraftsRemaining: Int) async -> ProEntitlementState {
        if case .free = entitlementState {
            return .free(craftsRemaining: freeCraftsRemaining)
        }
        return entitlementState
    }

    nonisolated func entitlementChanges() -> AsyncStream<Void> {
        changeStream
    }

    func restore(freeCraftsRemaining: Int) async throws -> ProRestoreResult {
        if restoreResult == .restored {
            entitlementState = restoredEntitlement
        }
        return restoreResult
    }

    func manageSubscriptions() async throws {
        manageSubscriptionsCount += 1
    }

    func set(product: ProProduct?) {
        self.product = product
    }

    func set(purchaseResult: ProPurchaseResult) {
        self.purchaseResult = purchaseResult
    }

    func set(purchaseEntitlement: ProEntitlementState) {
        self.purchaseEntitlement = purchaseEntitlement
    }

    func set(entitlement: ProEntitlementState) {
        entitlementState = entitlement
    }

    func set(restoreResult: ProRestoreResult) {
        self.restoreResult = restoreResult
    }

    func set(restoredEntitlement: ProEntitlementState) {
        self.restoredEntitlement = restoredEntitlement
    }

    func emitEntitlementChange() {
        changeContinuation.yield(())
    }
}
