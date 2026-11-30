import Foundation
import XCTest
@testable import CraftberryPro

final class ProEntitlementStateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testActiveSubscriptionIsPro() {
        let renewsOn = now.addingTimeInterval(30 * 24 * 60 * 60)
        let snapshot = ProSubscriptionSnapshot(
            isActive: true,
            renewsOn: renewsOn,
            hasEverSubscribed: true
        )

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: 0, now: now)

        XCTAssertEqual(state, .pro(renewsOn: renewsOn))
        XCTAssertTrue(state.isPro)
    }

    func testActiveSubscriptionWithoutRenewalDateIsPro() {
        let snapshot = ProSubscriptionSnapshot(isActive: true, hasEverSubscribed: true)

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: 0, now: now)

        XCTAssertEqual(state, .pro(renewsOn: nil))
        XCTAssertTrue(state.isPro)
    }

    func testGracePeriodInFutureIsPro() {
        let endsOn = now.addingTimeInterval(60 * 60)
        let snapshot = ProSubscriptionSnapshot(
            gracePeriodEndsOn: endsOn,
            hasEverSubscribed: true
        )

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: 0, now: now)

        XCTAssertEqual(state, .gracePeriod(endsOn: endsOn))
        XCTAssertTrue(state.isPro)
    }

    func testGracePeriodEndedIsNotPro() {
        let endsOn = now.addingTimeInterval(-60)
        let snapshot = ProSubscriptionSnapshot(
            gracePeriodEndsOn: endsOn,
            hasEverSubscribed: true
        )

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: 0, now: now)

        XCTAssertEqual(state, .expired)
        XCTAssertFalse(state.isPro)
    }

    func testLapsedSubscriptionIsExpired() {
        let snapshot = ProSubscriptionSnapshot(hasEverSubscribed: true)

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: 0, now: now)

        XCTAssertEqual(state, .expired)
        XCTAssertFalse(state.isPro)
    }

    func testNeverSubscribedIsFreeWithClampedCount() {
        let snapshot = ProSubscriptionSnapshot()

        let state = ProEntitlementState.resolve(snapshot, freeCraftsRemaining: -2, now: now)

        XCTAssertEqual(state, .free(craftsRemaining: 0))
        XCTAssertFalse(state.isPro)
    }

    func testFreeCraftsRemainingIsOnlyDefinedBelowPro() {
        XCTAssertEqual(ProEntitlementState.free(craftsRemaining: 4).freeCraftsRemaining, 4)
        XCTAssertEqual(ProEntitlementState.expired.freeCraftsRemaining, 0)
        XCTAssertNil(ProEntitlementState.pro(renewsOn: nil).freeCraftsRemaining)
        XCTAssertNil(ProEntitlementState.gracePeriod(endsOn: now).freeCraftsRemaining)
    }
}
