import Foundation

/// The one auto-renewable subscription the app offers, without StoreKit types.
public struct ProProduct: Equatable, Sendable {
    /// The StoreKit product identifier, supplied by the app.
    public let id: String
    /// The localized product name from the App Store.
    public let displayName: String
    /// The localized price from the App Store, for example `US$0.99`. Never hardcode a price.
    public let displayPrice: String
    /// Whether this Apple ID can still claim the introductory offer.
    public let isEligibleForIntroOffer: Bool
    public let freeTrialDescription: String?

    public init(
        id: String,
        displayName: String,
        displayPrice: String,
        isEligibleForIntroOffer: Bool,
        freeTrialDescription: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.displayPrice = displayPrice
        self.isEligibleForIntroOffer = isEligibleForIntroOffer
        self.freeTrialDescription = freeTrialDescription
    }
}
