/// The typed outcome of a purchase attempt.
public enum ProPurchaseResult: Equatable, Sendable {
    /// StoreKit verified and finished the transaction.
    case purchased
    /// Ask to Buy: approval is pending. The unlock arrives through the entitlement stream.
    case pending
    /// The user dismissed the App Store sheet.
    case cancelled
    /// StoreKit or verification failed. `reason` is diagnostic, not display copy.
    case failed(reason: String)
    /// The product could not be loaded, for example when offline.
    case unavailable(reason: String)
}

/// The outcome of a restore attempt.
public enum ProRestoreResult: Equatable, Sendable {
    case restored
    case nothingToRestore
}
