import Foundation
import XCTest
@testable import CraftberryPro

final class ProEntitlementServiceTests: XCTestCase {
    func testTransactionFinishesOnlyAfterBackendDelivery() async throws {
        let recorder = DeliveryRecorder()
        let delivery = ProTransactionDelivery { _ in
            await recorder.append("synchronize")
            return true
        }
        let granted = try await delivery.deliver("signed-transaction") { await recorder.append("finish") }
        XCTAssertTrue(granted)
        let events = await recorder.events
        XCTAssertEqual(events, ["synchronize", "finish"])
    }

    func testFailedBackendDeliveryLeavesTransactionUnfinished() async {
        let recorder = DeliveryRecorder()
        let delivery = ProTransactionDelivery { _ in throw DeliveryFailure.unavailable }
        do {
            _ = try await delivery.deliver("signed-transaction") { await recorder.append("finish") }
            XCTFail("A failed delivery must be retried, not finished.")
        } catch { }
        let events = await recorder.events
        XCTAssertTrue(events.isEmpty)
    }

    private let renewalDate = Date(timeIntervalSince1970: 2_000_000_000)

    // MARK: - Offer

    func testLoadProductPassesThroughStorePrice() async throws {
        let store = FakeProStore()
        await store.set(product: Self.product(displayPrice: "€0,99", isEligibleForIntroOffer: true))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)

        let product = try await service.loadProduct()

        XCTAssertEqual(product.displayPrice, "€0,99")
    }

    func testLoadProductReportsIntroOfferEligibility() async throws {
        let store = FakeProStore()
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)

        await store.set(product: Self.product(isEligibleForIntroOffer: true))
        let eligible = try await service.loadProduct()
        XCTAssertTrue(eligible.isEligibleForIntroOffer)

        await store.set(product: Self.product(isEligibleForIntroOffer: false))
        let ineligible = try await service.loadProduct()
        XCTAssertFalse(ineligible.isEligibleForIntroOffer)
    }

    // MARK: - Purchase

    func testPurchaseSuccessRefreshesEntitlement() async {
        let store = FakeProStore()
        await store.set(purchaseResult: .purchased)
        await store.set(purchaseEntitlement: .pro(renewsOn: renewalDate))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)
        _ = await service.start()

        let result = await service.purchase()

        XCTAssertEqual(result, .purchased)
        let state = await service.state
        XCTAssertEqual(state, .pro(renewsOn: renewalDate))
        XCTAssertTrue(state.isPro)
    }

    func testPendingPurchaseLeavesEntitlementFree() async {
        let store = FakeProStore()
        await store.set(purchaseResult: .pending)
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 3)
        _ = await service.start()

        let result = await service.purchase()

        XCTAssertEqual(result, .pending)
        let state = await service.state
        XCTAssertEqual(state, .free(craftsRemaining: 3))
    }

    func testCancelledPurchaseLeavesEntitlementFree() async {
        let store = FakeProStore()
        await store.set(purchaseResult: .cancelled)
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 3)
        _ = await service.start()

        let result = await service.purchase()

        XCTAssertEqual(result, .cancelled)
        let state = await service.state
        XCTAssertEqual(state, .free(craftsRemaining: 3))
    }

    func testFailedPurchaseLeavesEntitlementFree() async {
        let store = FakeProStore()
        await store.set(purchaseResult: .failed(reason: "verification failed"))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 3)
        _ = await service.start()

        let result = await service.purchase()

        XCTAssertEqual(result, .failed(reason: "verification failed"))
        let state = await service.state
        XCTAssertEqual(state, .free(craftsRemaining: 3))
    }

    // MARK: - Restore

    func testRestoreFindsEntitlement() async throws {
        let store = FakeProStore()
        await store.set(restoreResult: .restored)
        await store.set(restoredEntitlement: .pro(renewsOn: renewalDate))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)
        _ = await service.start()

        let result = try await service.restore()

        XCTAssertEqual(result, .restored)
        let state = await service.state
        XCTAssertEqual(state, .pro(renewsOn: renewalDate))
    }

    func testRestoreFindsNothing() async throws {
        let store = FakeProStore()
        await store.set(restoreResult: .nothingToRestore)
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)
        _ = await service.start()

        let result = try await service.restore()

        XCTAssertEqual(result, .nothingToRestore)
        let state = await service.state
        XCTAssertEqual(state, .free(craftsRemaining: 0))
    }

    // MARK: - Entitlement

    func testEntitlementOnLaunch() async {
        let store = FakeProStore()
        await store.set(entitlement: .pro(renewsOn: renewalDate))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)

        let state = await service.start()

        XCTAssertEqual(state, .pro(renewsOn: renewalDate))
        let stored = await service.state
        XCTAssertEqual(stored, .pro(renewsOn: renewalDate))
    }

    func testGracePeriodCountsAsPro() async {
        let store = FakeProStore()
        let endsOn = Date().addingTimeInterval(60 * 60)
        await store.set(entitlement: .gracePeriod(endsOn: endsOn))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)

        let state = await service.start()

        XCTAssertEqual(state, .gracePeriod(endsOn: endsOn))
        XCTAssertTrue(state.isPro)
    }

    func testEntitlementChangeEventPublishesNewState() async {
        let store = FakeProStore()
        await store.set(entitlement: .free(craftsRemaining: 5))
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)
        let states = await service.states()

        _ = await service.start()
        await store.set(entitlement: .pro(renewsOn: renewalDate))
        await store.emitEntitlementChange()

        let changed = await waitForState(.pro(renewsOn: renewalDate), from: service)
        XCTAssertEqual(changed, .pro(renewsOn: renewalDate))

        var iterator = states.makeAsyncIterator()
        let initial = await iterator.next()
        let update = await iterator.next()
        XCTAssertEqual(initial, .free(craftsRemaining: 5))
        XCTAssertEqual(update, .pro(renewsOn: renewalDate))
    }

    func testFreeCraftsRemainingUpdateRecomputesState() async {
        let store = FakeProStore()
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)
        _ = await service.start()

        let state = await service.updateFreeCraftsRemaining(2)

        XCTAssertEqual(state, .free(craftsRemaining: 2))
    }

    // MARK: - Manage subscriptions

    func testManageSubscriptionsCallsTheStore() async throws {
        let store = FakeProStore()
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)

        try await service.manageSubscriptions()

        let count = await store.manageSubscriptionsCount
        XCTAssertEqual(count, 1)
    }

    // MARK: - Free allowance

    func testGenerationAllowanceUpdatesTheFreeCount() async {
        let store = FakeProStore()
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 5)

        let state = await service.updateAllowance(freeCraftsRemaining: 3, isPro: false)

        XCTAssertEqual(state, .free(craftsRemaining: 3))
        let latest = await service.state
        XCTAssertEqual(latest, .free(craftsRemaining: 3))
    }

    func testServerProFlagWinsUntilTheStoreReportsPro() async {
        let store = FakeProStore()
        let service = ProEntitlementService(store: store, freeCraftsRemaining: 0)

        let state = await service.updateAllowance(freeCraftsRemaining: 0, isPro: true)

        XCTAssertEqual(state, .pro(renewsOn: nil))
        XCTAssertTrue(state.isPro)
    }

    // MARK: - Helpers

    private static func product(
        displayPrice: String = "US$0.99",
        isEligibleForIntroOffer: Bool
    ) -> ProProduct {
        ProProduct(
            id: "test.pro.monthly",
            displayName: "Craftberry Pro",
            displayPrice: displayPrice,
            isEligibleForIntroOffer: isEligibleForIntroOffer
        )
    }

    private func waitForState(
        _ expected: ProEntitlementState,
        from service: ProEntitlementService,
        timeout: Duration = .seconds(2)
    ) async -> ProEntitlementState {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            let state = await service.state
            if state == expected {
                return state
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await service.state
    }
}

private actor DeliveryRecorder {
    private(set) var events: [String] = []
    func append(_ event: String) { events.append(event) }
}

private enum DeliveryFailure: Error { case unavailable }
