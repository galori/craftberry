/// The StoreKit seam. The app uses `ProEntitlementService`; tests inject a fake store.
public protocol ProStore: Sendable {
    /// Loads the configured auto-renewable subscription.
    func loadProduct() async throws -> ProProduct

    /// Starts a purchase and returns a typed outcome.
    func purchase() async -> ProPurchaseResult

    /// Reads the current entitlement and projects it into a UI state.
    func entitlement(freeCraftsRemaining: Int) async -> ProEntitlementState

    /// Emits once per entitlement change, so the app can refresh its state.
    func entitlementChanges() -> AsyncStream<Void>

    /// Restores purchases from the App Store.
    func restore(freeCraftsRemaining: Int) async throws -> ProRestoreResult

    /// Presents the system subscription management surface.
    func manageSubscriptions() async throws
}

/// Errors the target reports without exposing StoreKit types.
public enum ProStoreError: Error, Equatable, Sendable {
    /// No product matched the configured identifier.
    case productUnavailable(productID: String)
}

public struct ProTransactionDelivery: Sendable {
    private let synchronize: @Sendable (String) async throws -> Bool

    public init(synchronize: @escaping @Sendable (String) async throws -> Bool) {
        self.synchronize = synchronize
    }

    public func deliver(_ signedTransaction: String, finish: @Sendable () async -> Void) async throws -> Bool {
        let granted = try await synchronize(signedTransaction)
        await finish()
        return granted
    }
}
