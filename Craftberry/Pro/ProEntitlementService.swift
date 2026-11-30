import Foundation

/// The app-facing entry point. Owns the current entitlement state and keeps it in
/// sync with the store's change notifications.
public actor ProEntitlementService {
    /// The latest state. Before `start()` this is the free state with the supplied count.
    public private(set) var state: ProEntitlementState

    private let store: ProStore
    private var freeCraftsRemaining: Int
    private var serverReportsPro = false
    private let stateStream: AsyncStream<ProEntitlementState>
    private let stateContinuation: AsyncStream<ProEntitlementState>.Continuation
    private var updatesTask: Task<Void, Never>?

    public init(store: ProStore, freeCraftsRemaining: Int) {
        let remaining = max(0, freeCraftsRemaining)
        let stream = AsyncStream.makeStream(of: ProEntitlementState.self)
        self.store = store
        self.freeCraftsRemaining = remaining
        self.state = .free(craftsRemaining: remaining)
        self.stateStream = stream.stream
        self.stateContinuation = stream.continuation
    }

    /// Reads the current entitlement, starts listening for StoreKit updates, and
    /// returns the state. Call once at launch; later calls only refresh.
    public func start() async -> ProEntitlementState {
        if updatesTask == nil {
            let changes = store.entitlementChanges()
            updatesTask = Task { [weak self] in
                for await _ in changes {
                    guard let self else { return }
                    _ = await self.refreshAndPublish()
                }
            }
        }
        return await refreshAndPublish()
    }

    /// A single-consumer stream of states. `start()` yields the first value, then
    /// every entitlement change yields another.
    public func states() -> AsyncStream<ProEntitlementState> {
        stateStream
    }

    /// Loads the product so the paywall can show its price and trial eligibility.
    public func loadProduct() async throws -> ProProduct {
        try await store.loadProduct()
    }

    /// Purchases Pro, then refreshes the entitlement when StoreKit reports success.
    public func purchase() async -> ProPurchaseResult {
        let result = await store.purchase()
        if result == .purchased {
            _ = await refreshAndPublish()
        }
        return result
    }

    /// Restores purchases, then refreshes the entitlement when one was found.
    public func restore() async throws -> ProRestoreResult {
        let result = try await store.restore(freeCraftsRemaining: freeCraftsRemaining)
        if result == .restored {
            _ = await refreshAndPublish()
        }
        return result
    }

    /// Updates the server-held free count and recomputes the state.
    public func updateFreeCraftsRemaining(_ remaining: Int) async -> ProEntitlementState {
        freeCraftsRemaining = max(0, remaining)
        return await refreshAndPublish()
    }

    /// Applies the allowance a generation response reported. The server owns the free
    /// count, and its Pro flag covers a purchase or lapse that StoreKit has not
    /// delivered to this device yet.
    public func updateAllowance(freeCraftsRemaining: Int, isPro: Bool) async -> ProEntitlementState {
        self.freeCraftsRemaining = max(0, freeCraftsRemaining)
        serverReportsPro = isPro
        return await refreshAndPublish()
    }

    public func manageSubscriptions() async throws {
        try await store.manageSubscriptions()
    }

    private func refreshAndPublish() async -> ProEntitlementState {
        var newState = await store.entitlement(freeCraftsRemaining: freeCraftsRemaining)
        if serverReportsPro, !newState.isPro {
            newState = .pro(renewsOn: nil)
        }
        state = newState
        stateContinuation.yield(newState)
        return newState
    }
}
