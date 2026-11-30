import Foundation

/// What the app may show about Pro access. No StoreKit type appears here.
public enum ProEntitlementState: Equatable, Sendable {
    /// Never subscribed; `craftsRemaining` comes from the server allowance.
    case free(craftsRemaining: Int)
    /// An active subscription. `renewsOn` is nil when it will not auto-renew.
    case pro(renewsOn: Date?)
    /// Billing failed but access continues until `endsOn`. Grace counts as Pro.
    case gracePeriod(endsOn: Date)
    /// A subscription existed before and is no longer active.
    case expired

    /// Whether the user has Pro access right now.
    public var isPro: Bool {
        switch self {
        case .pro, .gracePeriod:
            return true
        case .free, .expired:
            return false
        }
    }

    /// Crafts the free allowance has left. Nil while Pro, because Pro has no limit.
    public var freeCraftsRemaining: Int? {
        switch self {
        case .free(let remaining):
            return max(0, remaining)
        case .expired:
            // A lapsed subscription puts the user back on the free tier with none left.
            return 0
        case .pro, .gracePeriod:
            return nil
        }
    }
}

/// A StoreKit-free snapshot of the current subscription, resolved into an entitlement state.
struct ProSubscriptionSnapshot: Equatable {
    var isActive = false
    var renewsOn: Date?
    var gracePeriodEndsOn: Date?
    var hasEverSubscribed = false
}

extension ProEntitlementState {
    static func resolve(
        _ snapshot: ProSubscriptionSnapshot,
        freeCraftsRemaining: Int,
        now: Date
    ) -> ProEntitlementState {
        if let endsOn = snapshot.gracePeriodEndsOn {
            return endsOn > now ? .gracePeriod(endsOn: endsOn) : .expired
        }
        if snapshot.isActive {
            return .pro(renewsOn: snapshot.renewsOn)
        }
        if snapshot.hasEverSubscribed {
            return .expired
        }
        return .free(craftsRemaining: max(0, freeCraftsRemaining))
    }
}
