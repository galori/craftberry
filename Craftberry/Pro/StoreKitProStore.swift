import Foundation
import StoreKit

/// The live StoreKit 2 implementation of `ProStore`.
///
/// Create one instance at launch and keep it alive: it owns the app's single
/// `Transaction.updates` listener. The product identifier is supplied by the app,
/// so no bundle identifier is baked in.
public final class StoreKitProStore: ProStore {
    public let productID: String

    private let presentManageSubscriptions: @Sendable () async throws -> Void
    private let changes: AsyncStream<Void>
    private let changesContinuation: AsyncStream<Void>.Continuation
    private let updatesTask: Task<Void, Never>

    /// - Parameters:
    ///   - productID: The auto-renewable subscription identifier, for example
    ///     `"<bundle-id>.pro.monthly"`.
    ///   - presentManageSubscriptions: Presents the system manage-subscriptions UI.
    ///     The app supplies this because the presentation anchor is UI code.
    public init(
        productID: String,
        presentManageSubscriptions: @escaping @Sendable () async throws -> Void
    ) {
        self.productID = productID
        self.presentManageSubscriptions = presentManageSubscriptions

        let stream = AsyncStream.makeStream(of: Void.self)
        changes = stream.stream
        changesContinuation = stream.continuation
        updatesTask = Task { [productID, continuation = stream.continuation] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result,
                      transaction.productID == productID else { continue }
                await transaction.finish()
                continuation.yield(())
            }
        }
    }

    deinit {
        updatesTask.cancel()
        changesContinuation.finish()
    }

    public func loadProduct() async throws -> ProProduct {
        guard let product = try await Product.products(for: [productID]).first else {
            throw ProStoreError.productUnavailable(productID: productID)
        }

        let isEligibleForIntroOffer: Bool
        if let subscription = product.subscription {
            isEligibleForIntroOffer = await subscription.isEligibleForIntroOffer
        } else {
            isEligibleForIntroOffer = false
        }

        return ProProduct(
            id: product.id,
            displayName: product.displayName,
            displayPrice: product.displayPrice,
            isEligibleForIntroOffer: isEligibleForIntroOffer
        )
    }

    public func purchase() async -> ProPurchaseResult {
        let product: Product
        do {
            guard let loaded = try await Product.products(for: [productID]).first else {
                let error = ProStoreError.productUnavailable(productID: productID)
                return .unavailable(reason: String(describing: error))
            }
            product = loaded
        } catch {
            return .unavailable(reason: String(describing: error))
        }

        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    return .failed(reason: String(describing: verification))
                }
                await transaction.finish()
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed(reason: "unknown purchase result")
            }
        } catch {
            return .failed(reason: String(describing: error))
        }
    }

    public func entitlement(freeCraftsRemaining: Int) async -> ProEntitlementState {
        let snapshot = await currentSnapshot()
        return ProEntitlementState.resolve(
            snapshot,
            freeCraftsRemaining: freeCraftsRemaining,
            now: Date()
        )
    }

    public func entitlementChanges() -> AsyncStream<Void> {
        changes
    }

    public func restore(freeCraftsRemaining: Int) async throws -> ProRestoreResult {
        try await AppStore.sync()
        let state = await entitlement(freeCraftsRemaining: freeCraftsRemaining)
        return state.isPro ? .restored : .nothingToRestore
    }

    public func manageSubscriptions() async throws {
        try await presentManageSubscriptions()
    }

    private func currentSnapshot() async -> ProSubscriptionSnapshot {
        var snapshot = ProSubscriptionSnapshot()

        if let result = await Transaction.currentEntitlement(for: productID),
           case .verified(let transaction) = result,
           transaction.revocationDate == nil {
            snapshot.isActive = true
            snapshot.renewsOn = transaction.expirationDate
        }

        if let latest = await Transaction.latest(for: productID), case .verified = latest {
            snapshot.hasEverSubscribed = true
        }

        if let subscription = try? await Product.products(for: [productID]).first?.subscription,
           let statuses = try? await subscription.status {
            for status in statuses {
                guard case .verified(let transaction) = status.transaction,
                      transaction.productID == productID else { continue }
                if status.state == .inGracePeriod {
                    if case .verified(let renewal) = status.renewalInfo {
                        snapshot.gracePeriodEndsOn = renewal.gracePeriodExpirationDate
                    }
                } else if status.state == .subscribed {
                    snapshot.isActive = true
                    snapshot.renewsOn = transaction.expirationDate
                } else if status.state == .expired || status.state == .revoked {
                    snapshot.hasEverSubscribed = true
                }
            }
        }

        return snapshot
    }
}
